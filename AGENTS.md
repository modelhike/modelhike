# modelhike agent notes

Package-local working notes for agents. Keep this file current when package structure, commands, public contracts, generated artifacts, or verification workflows change.

## Scope

`modelhike` is the core deterministic ModelHike compiler package: `.modelhike` parsing, arena-backed model representation, TemplateSoup/SoupyScript rendering, pipeline orchestration, Canonical Semantic IR, behavioral verification, and reference emission. The offline WASM playground bridge, ABI, worker, and UI live in `modelhike-blueprints/src/wasm/`. It depends on `regex_builder`, Blood `verify`, and Blood `decimal`; downstream packages are `modelhike_blueprints` and `modelhike_cli`.

## Commands

Run normal Blood commands from this package directory:

```sh
# inner loop
blood test
blood test src/modelling/loader_tests.blood
blood test -k '<test-name-substring>' src/semantics/verifier_tests.blood

# finish gate
blood check
blood lint modelhike
BLOOD_NO_VERDICT_CACHE=1 blood test
```

`BLOOD_NO_VERDICT_CACHE=1` is important here because proof-backed verification tests must execute against current inputs rather than cached verdicts.

When this checkout is a member of the ModelHike monorepo workspace, run commands through `../../scripts/workspace` (for example `../../scripts/workspace test modelhike`) so sibling dependencies resolve locally during development. For workflows that must execute with this package as the working directory, use `../../scripts/workspace --in modelhike ...` from the monorepo root-equivalent invocation or `scripts/workspace --in modelhike ...` at the monorepo root.

Package-directory workflows:

```sh
# regenerate embedded DSL resources after editing dsl/*.dsl.md
blood run modelhike.embedding.main

# build and run the core devtester smoke executable
blood build modelhike.main -o /tmp/modelhike-devtester
/tmp/modelhike-devtester
/tmp/modelhike-devtester --input path/to/input.modelhike
```

In the monorepo, run package-directory workflows through the overlay, for example `scripts/workspace --in modelhike run modelhike.embedding.main` from the monorepo root.

## Source map

| Path | Responsibility |
|---|---|
| `src/foundation/` | source spans, diagnostics, canonical JSON, digests, assets, regex helpers, pluralization, text utilities |
| `src/modelling/` | input loading, parsing, `ModelSpace` arenas and typed IDs, first-class model/wrapper types, `model_contract.blood` traits (`ModelJson`, `ToTemplateValue`, `ModelWrapper`, `ModelType<Id>`, `ModelBlockParser<T>`), APIs, annotations, CodeLogic, extended DSL objects, and lossless `ModelSpace` JSON |
| `src/scripting/` | TemplateSoup/SoupyScript values, contexts, expressions, statements, modifiers, operators, wrappers, blueprint loading/aggregation, and `BlueprintCapabilities` manifests |
| `src/pipeline/` | hydration, annotation processing, validation, rendering, artifact plans, lenient and strict persistence |
| `src/semantics/` | Canonical IR, lowering, interpreter, finite verification, reference emission, diffing, conformance, monitoring, docs/evidence/cache/orchestration |
| `dsl/` | canonical DSL specifications (`*.dsl.md`); these are the grammar source of truth. `README.md` is the language index and `detailed-examples.md` is an illustrative showcase, not grammar |
| `src/fixtures/` | checked-in react, verification, and regex golden-corpus fixtures |
| `devtester/` | executable smoke harness for parse → hydrate → annotations → validate plus leave-workflow verification |
| `src/embedding/`, `tools/` | committed generated DSL embedding and its generator |

The detailed subsystem documentation is in `docs/`; read the relevant guide before editing a subsystem.

`README.md` is the landing page and `docs/quickstart.md` is the guided walkthrough. Their commands, file counts, and output come from a clean clone of `modelhike-cli` at the release tag they name; re-run them when that tag changes. Keep implementation detail in `docs/`.

## Architectural invariants

1. **Determinism.** Preserve sorted paths, canonical JSON, fixed registration order, explicit verification profiles, stable digests, and byte-identical output for identical inputs.
2. **Pure core, explicit effects.** Parser, hydration, rendering, lowering, interpretation, exploration, diffing, and monitoring stay pure. Filesystem, process, environment, and libc effects belong only at public boundary functions with explicit `needs` declarations.
3. **Arena model.** `ModelSpace` owns typed arena tables and relationships use typed IDs. Do not introduce recursive ownership, deep-copied template object graphs, or unstable ordering.
4. **Source traceability.** Parsed objects retain `SourceSpan`, IR nodes retain source identity, emitted reference code carries source-map entries, and diagnostics/evidence should point back to authored model text whenever possible.
5. **Artifact-plan separation.** Rendering produces an in-memory `ArtifactPlan`; persistence is a separate explicit host decision. Dry-run must remain zero-write.
6. **Fail-closed trust boundaries.** Strict publication evaluates evidence before destination writes and rehashes staged bytes before promotion. Do not weaken these checks to make tests pass.
7. **Single semantics owner.** The IR interpreter is the reference execution semantics. Reference emission, conformance, monitoring, and verification cross-check it rather than redefining behavior.
8. **Compatibility.** `.modelhike` grammar, blueprint template language/files, and generated non-Blood target output are external compatibility surfaces. Do not break them silently.

## Generated artifacts and fixtures

- `src/embedding/dsl_embedded.blood`, `src/embedding/dsl_embedded_tests.blood`, `src/fixtures/verify_embedded.blood`, and `src/fixtures/verify_embedded_tests.blood` are generated by `tools/embed_dsl.blood` from `dsl/*.dsl.md` and `src/fixtures/verify/`. Never hand-edit them; run `blood run modelhike.embedding.main` from this package directory after DSL or fixture edits.
- `src/semantics/leave_ref.blood` is generated by `RefEmitter` and pinned byte-for-byte by tests. Do not hand-edit it. There is no separate regeneration command; when intentional emitter or fixture changes alter the output, refresh it from the same `RefEmitter.emit(ir, "leaveref")` computation used by `ref_emitter_tests.blood` in the same change.
- `src/fixtures/regex_golden/` pins normalized regex behavior byte-for-byte. Its expected files encode two deliberate contracts: contiguous tag runs enumerate every tag individually, and the content-line matcher suppresses the trailing empty end-of-input match.
- Blood has no compile-time file access, so committed generated embeddings are intentional and their generated tests pin digests/lengths.

## Extending the regex golden corpus

`src/fixtures/regex_golden/` holds `corpus.txt` (inputs), `words.txt`, and the expected output files for the pattern groups exercised by `src/scripting/regex_golden_tests.blood`. To extend coverage:

1. Add the new inputs to `corpus.txt` (and words to `words.txt` when pluralizer coverage is intended).
2. Recompute every affected expected file with the same computation functions used by `regex_golden_tests.blood`; do not edit only the tail of an expected file by hand, because ordering and normalization are contractual.
3. Review the diff carefully for unintended regex-engine drift, then run `BLOOD_NO_VERDICT_CACHE=1 blood test src/scripting/regex_golden_tests.blood`.

The expected files encode two deliberate behavior contracts: contiguous tag runs enumerate every tag individually, and the content-line matcher suppresses the trailing empty match at end of input.

## DSL and semantics notes

- The canonical grammar documents live in `dsl/`; update them in the same change as any syntax behavior change.
- Blueprint rendering seeds `model_json` with `SemanticLowerer.semantic_fingerprint_json(ms)` and `model_document_json` with `ms.to_json()`. Keep the fingerprint JSON shape compatible with blueprint runtimes that embed it (for example `playground-mock-backend-js`); the model document must preserve every `ModelSpace` construct without loss.
- Model types implement `ModelJson`, `ModelType<Id>`, and `ModelWrapper` in their own `src/modelling/*.blood` file. The generic `encode_arena_json`, `validate_arena`, and `lower_arena` drivers require those bounds at compile time; add new arena types through the same contracts rather than centralized switch tables.
- `IrVerifyModel` and `BfsExplorer` are independent finite-exploration paths and must agree exactly on exhaustive state/edge counts and counterexample traces.
- `RefEmitter` support boundaries are explicit and recorded as coverage notes. Do not claim broader verification/emission coverage in docs than the implementation actually provides.
- The core package declares no `@export` functions and owns no playground bridge. `modelhike-blueprints/src/wasm` owns the pure request handler, browser worker/UI, and `modelhike-blueprints.wasm_playground` `pg_*` ABI; keep native and WASM canonical JSON behavior identical there.
