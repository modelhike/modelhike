# WASM Playground

The playground is a fully offline computation surface for ModelHike. It uses the same parser, hydrator, semantic lowerer, interpreter, verifier, documentation generator, and conformance-harness emitter as the native core. It performs no network access, filesystem access, telemetry, or ambient service discovery.

The implementation has four layers:

| Layer | File | Role |
|---|---|---|
| Pure bridge | `src/wasm/playground.blood` | Request parsing, model lowering, canonical JSON responses |
| WASM ABI shim | `src/wasm/wasm_main.blood` | Exported memory/entry functions |
| Web Worker | `src/wasm/web/worker.js` | Versioned request protocol, caps, cancellation, stale-response control |
| UI shell | `src/wasm/web/index.html` | Browser-hosted offline playground UI |

---

## Pure computation architecture

The core bridge is:

```blood
pub fn Playground.handle(input: str) -> str
```

It accepts one UTF-8 text request and returns one single-line canonical JSON object. Canonical JSON has sorted object keys and no insignificant whitespace, so native and WASM responses can be compared byte-for-byte.

The bridge pipeline is:

```text
request text
  -> method/options/events framing
  -> InlineModelLoader
  -> ModelFileParser.parse_loaded
  -> HydrateModelsPass.hydrate
  -> ValidateModelsPass.validate
  -> SemanticLowerer.lower
  -> method-specific pure computation
  -> canonical JSON
```

No Web Worker or browser API is required by `Playground.handle`; it is testable as an ordinary pure Blood function.

---

## Request framing

The first line is the method name. Supported methods are exactly:

```text
parse
verify
explain
preview
step
```

Anything else returns `{"error":"unknown method: ..."}`. A request with no newline that is one of the supported methods is treated as that method with empty model text; otherwise it returns a malformed-request error.

### Basic methods

For `parse`, `explain`, and `preview`:

```text
<method>\n
<model text>
```

### `verify` options block

`verify` may include an options block terminated by a line containing exactly `--model--`:

```text
verify
max_states=128
max_depth=20
bounds=stock=-1..3,count=0..2
roles=employee,manager
--model--
<model text>
```

Options are newline-separated `key=value` pairs:

| Key | Semantics |
|---|---|
| `max_states` | Integer clamped to `1...512`; default `64` |
| `max_depth` | Integer clamped to `1...64`; default `12` |
| `bounds` | Empty clears discovered bounds; otherwise comma-separated `name=lo..hi` items |
| `roles` | Comma-separated nonempty role names replacing discovered roles when nonempty |

Integer bounds are normalized so low/high order does not matter, and overly wide ranges are capped to at most 17 inclusive values (`low` through `low + 16`). Without overrides, integer inputs discovered in the IR default to `-1...2`, roles are `any` plus roles referenced by transitions, and the profile ID is `playground-bounded`.

### `step` event block

`step` may include an event block terminated by `--model--`:

```text
step
submit|employee|
approve|manager|note=1
--model--
<model text>
```

Each event line is:

```text
trigger|role|k=v,...
```

- `trigger` is the transition trigger/action ID;
- `role` is the actor role;
- optional comma-separated `k=v` inputs are parsed as signed 64-bit integers;
- malformed numeric values parse as `0` at the bridge boundary;
- lines without enough `|` segments are ignored.

---

## Canonical JSON responses

All successful responses include a `method` field. Error-only responses use `error`.

### `parse`

Top-level keys:

| Key | Meaning |
|---|---|
| `method` | `"parse"` |
| `entities` / `flows` / `rules` / `transitions` | Counts |
| `semanticDigest` | SHA-256 of the canonical semantic fingerprint |
| `diagnostics` | Validation diagnostics with `severity`, `code`, `message`, `line`, `col` |
| `entityList` | Entity IDs/names/lines, fields, invariants |
| `flowList` | Flow IDs/names/initial states, states, transitions |
| `ruleList` | Rule IDs/names/lines, when/then/reject clauses, decision-table metadata |
| `coverage` | IR coverage IDs, statuses, reasons, source lines |

Field entries expose `name`, `typeId`, `required`, `primaryKey`, `constraints`, `validValues`, and `line`. Transition entries expose `id`, `from`, `to`, `trigger`, `roles`, nullable `guard`, and `line`.

### `verify`

Top-level keys:

| Key | Meaning |
|---|---|
| `states`, `edges` | Explored counts |
| `exhausted`, `cutoff`, `zeroTransitions` | Exploration shape |
| `violationId`, `violationSteps` | First invariant violation and witness length |
| `verdict` | `exhaustive_finite`, `bounded`, `violated`, or `zero_transitions` |
| `maxDepthReached` | Deepest reached BFS depth |
| `rejectedCount`, `unsupportedCount` | Guard/reject and unsupported outcome counts |
| `profile` | Effective bounded profile echo |
| `initialStateKey` | Canonical initial state key |
| `exploredStates` | Detailed per-state array |
| `exploredEdges` | Accepted/invariant-violating transition edges, capped at 400 entries |
| `edgesTruncated` | Whether edge output was capped |
| `rejectedEdges` | Rejected attempts, capped at 120 entries |
| `flowReachability` | Declared/reachable/unreachable/terminal states per flow |
| `invariantsChecked` | Required, valid-value, field, entity, and reject invariants |
| `violationTrace` | Detailed witness path when present |
| `scenarios` | Generated reachability/boundary/counterexample/acceptance scenarios |

State entries include BFS index/key/depth, lifecycle and value maps, initial/terminal flags, invariant status/violation details, parent index/action, path, and outgoing count. Edge entries include from/to indexes, trigger, role, action key, integer args, and outcome.

### `explain`

Top-level keys:

| Key | Meaning |
|---|---|
| `markdownBytes`, `markdownSha256` | Generated business-document size/hash |
| `traceabilityBytes`, `traceabilitySha256` | Traceability JSON size/hash |
| `opaqueCount` | Number of opaque notes |
| `markdown` | Business document markdown |
| `traceability` | Parsed traceability JSON value |
| `opaqueNotes` | Opaque semantics notes |

### `preview`

Top-level keys:

| Key | Meaning |
|---|---|
| `harnessBytes` | JavaScript harness byte length |
| `harnessSha256` | Harness SHA-256 |
| `emitted` | Whether harness text is nonempty |
| `harness` | Self-contained JavaScript harness source |
| `language` | `"javascript"` |

### `step`

Top-level keys:

| Key | Meaning |
|---|---|
| `steps` | Number of parsed input events |
| `outcomesSha256` | SHA-256 of canonical line-oriented outcome text |
| `initialState` | Initial key/lifecycles/values |
| `finalState` | Final key/lifecycles/values plus invariant status |
| `trace` | Per-step detailed outcomes |
| `availableTransitions` | Transitions available from final state |
| `allTransitions` | All IR transitions |
| `numericInputs` | Numeric input names discovered from the IR |

Trace entries include step index, trigger, role, input object, outcome (`accepted`, `rejected`, `invariant_violated`, or `unsupported`), code, reason, invariant ID, fired rules, typed rule outputs, before-state, and after-state.

---

## WASM ABI

`src/wasm/wasm_main.blood` is intentionally thin. It contains no system calls and exports the playground entry points with fixed names.

### `pg_run`

Logical signature:

```blood
@export("pg_run")
pub fn pg_run_export(input: [u8], mut out: [u8]) -> u32
```

At the JavaScript ABI boundary the worker passes input pointer/length and output pointer/length:

```text
pg_run(inPtr, inputLen, outPtr, outputCapacity) -> u32
```

Return-value contract:

- `n < 0x80000000`: success; exactly `n` bytes of UTF-8 canonical JSON were written to the output buffer;
- `0x80000000 | requiredLen`: output capacity was insufficient and no complete response is available; the low 31 bits are the required byte length.

The worker allocates a fixed maximum output buffer, so the high-bit truncation flag is surfaced as an output-cap error rather than silently truncating JSON.

### `pg_api_version`

```blood
@export("pg_api_version")
pub fn pg_api_version_export() -> u32
```

Returns exactly `1`.

### Memory exports

The module must also expose Blood runtime memory management exports:

- `blood_alloc(size, alignment)`;
- `blood_free(pointer, size)`;
- linear `memory`.

The worker checks for `pg_run` and `blood_alloc` during initialization and fails initialization if required exports are missing. If `__wasm_call_ctors` exists, it is invoked before use.

---

## Web Worker protocol

`src/wasm/web/worker.js` wraps the synchronous computational ABI in a versioned asynchronous message protocol.

Constants:

| Constant | Value |
|---|---|
| `PROTOCOL_VERSION` | `1` |
| `MAX_INPUT_BYTES` | `256 * 1024` (256 KiB) |
| `MAX_OUTPUT_BYTES` | `4 * 1024 * 1024` (4 MiB) |
| `DEFAULT_BUDGET_MS` | `2000` |
| budget cap | `10000` ms |

### Worker methods

| Method | Behavior |
|---|---|
| `init` | Instantiate the pinned WASM module and report `apiVersion` |
| `parse` | Run bridge method `parse` |
| `inspect` | Alias: runs bridge method `parse` |
| `explain` | Run bridge method `explain` |
| `verify` | Run bridge method `verify` with optional options text |
| `preview` | Run bridge method `preview` |
| `step` | Run bridge method `step` with optional event text |
| `replay` | Alias: runs bridge method `step` |
| `cancel` | Mark a request ID cancelled |

Every non-`init` compute message must include `protocolVersion: 1`, `requestId`, `method`, and `modelBytes`. `eventsText` is used by `step`/`replay`; `optionsText` is used by `verify`; `budgetMs` is optional.

### Response statuses

| Status | Meaning |
|---|---|
| `ok` | Computation completed within budget; includes `method`, `result`, `elapsedMs`, `scope: "bounded"` |
| `error` | Protocol, input-cap, output-cap, module, or computation error |
| `timeout` | Elapsed time exceeded the effective cooperative budget |
| `cancelled` | Cancellation was observed for the target/current request |

Unsupported protocol versions and unknown methods are explicit errors. Inputs larger than `MAX_INPUT_BYTES` are rejected before WASM memory allocation. Outputs requiring more than `MAX_OUTPUT_BYTES` are rejected using the ABI truncation flag.

### Stale responses, cancellation, and budgeting

The worker tracks the newest `currentRequestId`. If a newer request supersedes an older one, the older response is dropped instead of being posted. `cancel` records `cancelRequestId`; when the currently executing request completes, the cancellation is consumed and a cancelled response is returned.

WASM execution is synchronous inside the worker, so timeout enforcement is cooperative: elapsed time is checked after the bounded computation returns. The bounded verifier profile and input/output caps are the hard resource controls; the millisecond budget is a responsiveness guard, not a preemptive termination mechanism.

### Browser and test embedding

In a browser worker, the script fetches `modelhike_playground.wasm` relative to itself and instantiates it once. No network service is involved after static asset delivery; computation itself is offline.

For non-browser tests, the file exports through CommonJS:

```text
initWorker, handleMessage, PROTOCOL_VERSION, MAX_INPUT_BYTES, DEFAULT_BUDGET_MS
```

This allows a host to inject scope/wasm bytes and exercise the exact protocol deterministically.

---

## Operational rules

1. Treat `Playground.handle` output as data, not as trusted executable markup.
2. Keep the WASM artifact and worker protocol versioned together.
3. Use bounded profiles; do not attempt unbounded verification in a browser worker.
4. Validate `apiVersion === 1` during initialization.
5. Surface output-cap errors to users rather than retrying with truncated JSON.
6. Use cancellation for UI responsiveness, but rely on bounded computation for resource safety.
7. Preserve canonical response bytes when comparing native and WASM behavior.
