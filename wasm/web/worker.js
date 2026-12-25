// ModelHike playground Web Worker: loads the pinned WASM module once and
// serves versioned requests (parse/inspect/verify/preview/step/cancel) with
// request IDs, stale-response invalidation, and budget caps. Offline only —
// no network, no filesystem, no telemetry.
'use strict';

const PROTOCOL_VERSION = 1;
const MAX_INPUT_BYTES = 256 * 1024;
const MAX_OUTPUT_BYTES = 4 * 1024 * 1024;
const DEFAULT_BUDGET_MS = 2000;

let wasmExports = null;
let wasmReady = null;
let currentRequestId = 0;
let cancelled = new Set();

async function loadModule(wasmBytes) {
    const mod = new WebAssembly.Module(wasmBytes);
    const inst = await WebAssembly.instantiate(mod, {});
    const e = inst.exports;
    if (e.__wasm_call_ctors) e.__wasm_call_ctors();
    if (typeof e.pg_run !== 'function' || typeof e.blood_alloc !== 'function') {
        throw new Error('wasm module missing required exports (pg_run/blood_alloc)');
    }
    return e;
}

function runSync(method, modelText, eventsText, optionsText) {
    let input = method + '\n';
    if (method === 'verify' && optionsText) {
        input += (optionsText.endsWith('\n') ? optionsText : optionsText + '\n') + '--model--\n' + modelText;
    } else if (method === 'step' && eventsText) {
        input += (eventsText.endsWith('\n') ? eventsText : eventsText + '\n') + '--model--\n' + modelText;
    } else {
        input += modelText;
    }
    const inputBytes = new TextEncoder().encode(input);
    if (inputBytes.length > MAX_INPUT_BYTES) {
        return { error: 'input exceeds ' + MAX_INPUT_BYTES + ' byte cap' };
    }
    const e = wasmExports;
    const inPtr = e.blood_alloc(inputBytes.length, 16) >>> 0;
    const outPtr = e.blood_alloc(MAX_OUTPUT_BYTES, 16) >>> 0;
    try {
        new Uint8Array(e.memory.buffer, inPtr, inputBytes.length).set(inputBytes);
        const n = e.pg_run(inPtr, inputBytes.length, outPtr, MAX_OUTPUT_BYTES) >>> 0;
        if (n & 0x80000000) {
            return { error: 'output exceeds ' + MAX_OUTPUT_BYTES + ' byte cap (need ' + (n & 0x7fffffff) + ')' };
        }
        const text = new TextDecoder().decode(new Uint8Array(e.memory.buffer, outPtr, n));
        return { result: JSON.parse(text) };
    } finally {
        e.blood_free(inPtr, inputBytes.length);
        e.blood_free(outPtr, MAX_OUTPUT_BYTES);
    }
}

// Message handling. `postMessage`/`onmessage` are injected by the host
// environment (browser Worker or the Node smoke-test harness).
function handleMessage(msg, reply) {
    const { requestId, method } = msg;
    if (msg.protocolVersion !== PROTOCOL_VERSION) {
        reply({ requestId, status: 'error', error: 'unsupported protocolVersion ' + msg.protocolVersion });
        return;
    }
    if (method === 'cancel') {
        cancelled.add(msg.cancelRequestId);
        reply({ requestId, status: 'cancelled', cancelRequestId: msg.cancelRequestId });
        return;
    }
    if (!['parse', 'inspect', 'explain', 'verify', 'preview', 'step', 'replay'].includes(method)) {
        reply({ requestId, status: 'error', error: 'unknown method ' + method });
        return;
    }
    if (!wasmExports) {
        reply({ requestId, status: 'error', error: 'wasm module not loaded' });
        return;
    }
    const effective = method === 'inspect' ? 'parse' : (method === 'replay' ? 'step' : method);
    currentRequestId = requestId;
    const budget = Math.min(msg.budgetMs || DEFAULT_BUDGET_MS, 10000);
    const start = Date.now();
    // synchronous bounded execution: the WASM module enforces finite caps via
    // the bounded explorer profile; the budget is enforced cooperatively.
    const outcome = runSync(effective, String(msg.modelBytes || ''), msg.eventsText ? String(msg.eventsText) : null, msg.optionsText ? String(msg.optionsText) : null);
    const elapsedMs = Date.now() - start;
    if (cancelled.has(requestId)) {
        cancelled.delete(requestId);
        reply({ requestId, status: 'cancelled', elapsedMs });
        return;
    }
    if (requestId !== currentRequestId) {
        // a newer request superseded this one; drop the stale response
        return;
    }
    if (elapsedMs > budget) {
        reply({ requestId, status: 'timeout', elapsedMs, budgetMs: budget });
        return;
    }
    if (outcome.error) {
        reply({ requestId, status: 'error', error: outcome.error, elapsedMs });
        return;
    }
    reply({ requestId, status: 'ok', method, result: outcome.result, elapsedMs, scope: 'bounded' });
}

function initWorker(scope, wasmBytesPromise) {
    wasmReady = wasmBytesPromise.then(bytes => { wasmExports = null; return loadModule(bytes); }).then(e => { wasmExports = e; });
    scope.onmessage = ev => {
        const msg = ev.data;
        if (msg.method === 'init') {
            wasmReady.then(
                () => scope.postMessage({ requestId: msg.requestId, status: 'ok', method: 'init', apiVersion: wasmExports.pg_api_version() }),
                err => scope.postMessage({ requestId: msg.requestId, status: 'error', error: String(err) })
            );
            return;
        }
        wasmReady.then(() => handleMessage(msg, out => scope.postMessage(out)));
    };
}

// Browser worker bootstrap
if (typeof self !== 'undefined' && typeof self.postMessage === 'function' && typeof document === 'undefined') {
    initWorker(self, fetch('modelhike_playground.wasm').then(r => r.arrayBuffer()));
}

// Node/CommonJS export for the smoke-test harness
if (typeof module !== 'undefined' && module.exports) {
    module.exports = { initWorker, handleMessage, PROTOCOL_VERSION, MAX_INPUT_BYTES, DEFAULT_BUDGET_MS };
}
