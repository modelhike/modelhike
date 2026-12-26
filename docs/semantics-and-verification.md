# Semantics and Verification

The `src/semantics/` subsystem gives ModelHike a machine-checkable behavioral meaning independent of any generated target language. It lowers supported DSL constructs into Canonical Semantic IR, interprets that IR deterministically, explores finite bounded state spaces, emits compilable Blood reference implementations, compares model revisions, checks generated targets for conformance, monitors runtime events, and produces evidence for strict publication gates.

The subsystem is pure except for the explicitly effectful evidence and target-conformance edges described in [architecture](architecture.md).

---

## Artifact Families

`src/semantics/cache.blood`'s `ArtifactManifestBuilder.all_families()` defines the canonical artifact-family list — the exact strings `"reference"`, `"exploration"`, `"target"`, `"scenarios"`, `"property"`, `"conformance"`, `"monitor"`, `"business-doc"`, `"report"`, and `"diff"` — used by `ArtifactManifestBuilder` when recording what a verification-first engineering run produced. Each family maps to a concrete implementation module:

| Family | Artifact | Implementation | Role | Current scope |
|---|---|---|---|---|
| reference | Blood reference implementation | `src/semantics/ref_emitter.blood` (`RefEmitter.emit`; example output `src/semantics/leave_ref.blood`) | Lowers supported IR into a deterministic, compilable, standalone Blood module with typed state, unrolled transitions, and compiled invariants | Entity/flow/field-constraint fragment with scalar field types; rules and decision tables are interpreted, not emitted (see emission boundaries below) |
| exploration | Finite verification model | `src/semantics/verifier.blood` (`IrVerifyModel` for `pkg/verify` plus the independent `BfsExplorer`) | Bounded exhaustive exploration of the IR state space with witness traces for violations | Full two-explorer cross-checking on the `leave`, `inventory`, and `order_payment` fixtures |
| target | Production implementation & strict publication | `src/pipeline/render.blood` (`GenerateCodePass`) + `src/pipeline/strict_publish.blood` (`StrictPublisher`) | Blueprint rendering into `ArtifactPlan`, staging, rehashing, fail-closed gate authorization, and atomic promotion | Fail-closed: `StrictPublisher.publish` refuses promotion unless `GatePolicy.evaluate` allows the evidence |
| scenarios | Deterministic scenarios | `src/semantics/verifier.blood` (`ScenarioGenerator.generate`) | Derives reachability, boundary, counterexample, and acceptance scenario descriptors from exploration results | Summary descriptors, not executable target test files |
| property | Seeded property-based testing & strict replay | Blood's `pkg/verify` (`verify.check`, `bt1_` witness tokens, `std.Tape.replaying_strict`) — demonstrated in `src/semantics/verifier_tests.blood` | Randomized property checking of interpreter behavior with deterministic shrinking and byte-exact tape replay | Authored per model/slice in test code; no generic runner wrapper yet |
| conformance | Target conformance | `src/semantics/conformance.blood` (`ConformanceRunner`, `ConformanceHarness.emit_js_harness`) | Differential execution of an IR-emitted JavaScript harness through the real `node` binary against interpreter expectations | `TypeScriptNode` implemented; `JavaSpring`, `ReactWeb`, `SqlitePersistence`, `MongoPersistence` declared but unprovisioned |
| monitor | Runtime event monitor | `src/semantics/monitor.blood` (`RuntimeMonitor`) | Ingests runtime events in order, deduplicates, buffers out-of-order events, detects gaps, and witnesses violations | Pure in-memory monitor with JSON checkpointing; no log/event collector adapter wired yet |
| business-doc | Source-linked business docs | `src/semantics/docs_gen.blood` (`BusinessDocGenerator`) | Generates human-readable business semantics documentation with construct-to-source traceability | Implemented for the full lowered IR, with explicit opaque-construct disclosure |
| report | Evidence bundle & strict gate policy | `src/semantics/evidence.blood` (`EvidenceBundle`, `GatePolicy`, `GatePolicy.evaluate`) | Content-hashed evidence identity, check/coverage records, and fail-closed authorization decisions | Implemented; consumed by `StrictPublisher` |
| diff | Behavioral diff & change-review questions | `src/semantics/behavioral_diff.blood` (`BehavioralDiff.compare`) | Compares two IR revisions under one shared finite profile and produces structured change-review questions | Implemented for state/edge/violation comparison within bounded exploration |

### Three distinct evidence levels

The design deliberately separates three kinds of evidence and never treats one level as proof of another:

1. **Compiler/pipeline correctness** — the pipeline itself behaves correctly (`orchestration.blood`'s lifecycle model, parser tests, differential rendering tests).
2. **Abstract business-model validity** — the authored model means what the business intended (`IrVerifyModel`/`BfsExplorer` exploration, `verify.check` property testing).
3. **Target implementation conformance and runtime observation** — generated code and running systems behave like the model (`ConformanceRunner`, `RuntimeMonitor`).

A proof at level 2 says nothing about level 3, and a passing level-3 conformance run says nothing about whether the model itself is valid. Evidence bundles record which level each check belongs to.

---

## Canonical Semantic IR

`SEMANTIC_IR_VERSION` is exactly `"modelhike-ir/1"`.

`SemanticLowerer.lower(ms, move input)` transforms a hydrated `ModelSpace` plus its `LoadedInput` into `SemanticIr`. It records both source identity and semantic fingerprints:

- `stored_source_digest` — SHA-256 over the canonical source snapshot;
- `stored_semantic_digest` — SHA-256 over the canonical semantic fingerprint;
- `SemanticIr.source_digest()` and `semantic_digest()` expose the stored values;
- `compute_semantic_digest()` recomputes the semantic digest.

### IR schema

`SemanticIr` fields:

| Field | Meaning |
|---|---|
| `schema_version` | Numeric schema version |
| `semantic_version` | `modelhike-ir/1` |
| `source_files` | Source file identities, digests, and source spans |
| `types` | Lowered type definitions |
| `entities` | Entities, fields, and invariants |
| `flows` | State machines and transitions |
| `rules` | Conditional/reject/decision rules |
| `coverage` | Semantic coverage for lowered, opaque, unsupported, or verified-ready constructs |
| `stored_source_digest` | Canonical source digest |
| `stored_semantic_digest` | Canonical semantic digest |

`IrSource` carries `source_id`, byte range, line, and column. `IrSourceFile` additionally carries file identifier/digest. Every entity, field, flow, transition, rule, and coverage item retains source linkage.

### Expressions

`Expr` is the semantic expression tree:

```text
LitInt, LitBool, LitStr, LitNull,
Field, Input,
BinOp(BinOpKind, Vec<Expr>), Not, InSet, IsPresent,
RoleIn, Conditional, Opaque
```

`BinOpKind` is `Eq`, `Ne`, `Lt`, `Le`, `Gt`, `Ge`, `And`, `Or`, `Add`, `Sub`, `Mul`, or `Div`.

`SemanticExpression.parse(text, prefer_input)` parses supported textual constraint/guard expressions into this tree. Unsupported text becomes opaque coverage rather than being silently interpreted.

### Entities, flows, and rules

- `IrEntity` has `id`, `name`, `fields`, `invariants`, and `source`.
- `IrField` has `name`, `type_id`, `required`, `primary_key`, `valid_values`, `constraints`, and `source`.
- `IrFlow` has `id`, `name`, declared `states`, `initial_state`, `transitions`, and `source`.
- `IrTransition` has `id`, `flow_name`, `from_state`, `to_state`, `trigger`, `roles`, optional guard, and source.
- `IrRule` has `when_clauses`, assignments, reject clauses/messages, and an optional decision table.
- `IrCoverageItem.status` is `VerifiedReady`, `Lowered`, `Opaque`, or `Unsupported`.

### What lowering covers today

`SemanticLowerer.lower` lowers these constructs into executable IR:

- **Entities** with fields (`type_id`, `required`, `primary_key`, `valid_values`, and parseable field constraint expressions).
- **Flows** with declared states, the initial state, transitions, actor roles, and parseable guard expressions.
- **Rules**, where expressible in the executable fragment:
  - conditional `when`/`then` rules whose `then` clause is an assignment with a known output target;
  - `constraint ... reject` rules, lowered into invariants;
  - single-clause formulas (only the first expression clause is executable);
  - scoring rules in the `when`/`points` pair form or the legacy `+N when condition` / `-N when condition` clause form;
  - classification rules in the `when ... -> label` / `otherwise -> label` form or the legacy `label when condition` clause form (first match wins);
  - first-hit decision tables whose row cell counts match the declared input/output columns.

### What is outside the executable fragment

Constructs outside the executable fragment are recorded in `ir.coverage` as `Opaque` or `Unsupported` items with source linkage and a reason string. Coverage describes **executable-IR lowering only** — it is not data loss: every parsed construct is also preserved losslessly in the model document (`ModelDocument.to_json`, seeded into blueprints as `model_document_json`, and exposed by generated runtimes as `MODEL.document` / `/api/v1/document`).

| Construct | Status | Reason (abridged) |
|---|---|---|
| DTO projections | `Opaque` | structural type information, not executable entity/flow/rule IR |
| UIViews | `Opaque` | structural semantics outside executable IR |
| Printables | `Opaque` | structural semantics outside executable IR |
| Config objects | `Opaque` | structural input, not executable transition semantics |
| Hierarchies | `Opaque` | relational semantics, not executable transition IR yet |
| Agents | `Opaque` | orchestration is structural, not interpreted as domain semantics |
| `CodeLogic` method bodies | `Opaque` | not lowered into executable IR; preserved in the full model document and compilable by blueprints (e.g. `playground-mock-backend-js` renders JavaScript) |
| Method signatures without bodies | `Unsupported` | no executable body; not treated as invariant-preserving actions |
| Transition action bodies | `Opaque` | preserved structurally; effects not executable IR yet |
| Workflow participants/waits/calls/messages | `Opaque` | structural but not executable transition semantics |
| Matching and decision-tree rule forms | `Opaque` | preserved as coverage items |
| Multi-clause formula bodies | `Opaque` | only the first expression clause is lowered |
| Non-`+N when` scoring clauses | `Opaque` | outside the executable scoring form |
| Non-`label when` classification clauses | `Opaque` | outside the executable classification form |
| Rules composition calls | `Opaque` | remote rule invocation is not executable IR yet |
| Free-standing rules assignments | `Opaque` | not lowered as executable effect semantics yet |
| Non-`first` decision-table hit policies | `Unsupported` | represented, but only first-hit execution is implemented |
| Unparseable constraint/guard expressions | `Opaque` | expression could not be lowered |
| Applied `@constraint` references | `Opaque` | constraint references are not lowered |

---

## Interpreter

`Interpreter` is the reference execution semantics for the IR.

### Runtime types

| Type | Role |
|---|---|
| `RuntimeVal` | `Absent`, `Null`, `Bool`, `Int`, or `Str` |
| `DomainState` | current field `values` plus lifecycle states |
| `Command` | action/trigger ID plus input arguments |
| `StepEnv` | actor role, input environment, clock |
| `EvalOutcome` | evaluated value or unsupported-expression marker |
| `StepOutcome` | accepted, rejected, invariant violation, or unsupported outcome |
| `InvariantIssue` | invariant ID, message, unsupported flag |

`DomainState.initial(ir)` constructs the initial lifecycle assignment. `Command.new(action_id).with_arg(name, value)` builds commands. `StepEnv.new(actor_role).with_input(name, value)` builds environments.

### Stepping

`Interpreter.step(ir, state, cmd, env)`:

1. selects at most one transition per flow: the first declaration matching the command's trigger (or exact transition ID) and the current lifecycle state; a known trigger with no transition from that state is rejected;
2. checks actor role constraints;
3. evaluates guards;
4. applies assignments/rules;
5. evaluates reject constraints;
6. checks post-state invariants;
7. returns a structured `StepOutcome`.

`StepOutcome` variants are:

```text
Accepted { next_state, rule_outputs, fired_rules }
Rejected { code, reason }
InvariantViolated { invariant_id, message, next_state }
Unsupported { item_id, reason }
```

`Interpreter.eval_expr` evaluates expression trees with no hidden coercion or host effects. `Interpreter.check_invariants` checks required fields, valid values, field constraints, entity invariants, and reject-derived invariants.

---

## Behavioral Verification

### Profiles and results

`FiniteProfile` bounds exploration:

| Field | Meaning |
|---|---|
| `max_states` | maximum distinct states; `0` means no positive-state cutoff in explorer logic |
| `max_depth` | maximum transition depth; `0` means no depth cutoff |
| `domain_bounds` | inclusive integer input domains |
| `roles` | roles available during enumeration |
| `profile_id` | stable profile identifier |

`DomainBound { input, lo, hi }` bounds one integer input. `FiniteProfile.digest()` fingerprints the full profile.

`BfsResult` reports:

```text
states, edges, exhausted, cutoff, violation_id,
violation_trace, zero_transitions
```

`VerdictStatus` variants are `ExhaustiveFinite`, `Bounded`, `Violated`, `Unknown`, `Unsupported`, `NotRun`, and `Stale`.

### Exploration APIs

`BfsExplorer.explore(ir, profile)` performs deterministic breadth-first exploration using the reference interpreter. It enumerates role/input combinations, canonicalizes states, applies depth/state cutoffs, and records the first invariant violation witness.

`IrVerifyModel { ir, profile }` adapts the same model to Blood's `verify` package. The adapter exposes:

- `IrVerifyModel.verify_step` — transition function;
- `IrVerifyModel.verify_failures` — invariant checker;
- `FiniteExploration.actions_for` — deterministic action enumeration;
- `FiniteExploration.initial_state` — initial state construction.

### Dual-explorer cross-checking

The same IR/profile pair is explored twice — once by Blood's `pkg/verify` engine through the `IrVerifyModel` adapter, once by the independent `BfsExplorer` — and the two explorations must agree exactly:

```blood
let ir = VerifyTestFixtures.lower_fixture("leave.modelhike", text)
let profile = VerifyTestFixtures.leave_profile()

// independent proof exploration through pkg/verify
let model = IrVerifyModel { ir: ir.clone(), profile: profile.clone() }
let found = verify.spec<IrVerifyModel, IrExplState, IrExplAction>(model)
    .try_explore(.{ name: "leave-good" })
assert found.space.is_exhausted()

// direct deterministic breadth-first cross-check
let bfs = BfsExplorer.explore(ir, profile)
assert bfs.exhausted
assert !bfs.cutoff

if found.verdict is verify.Proof.Proved { stats: verify.ProofStats.Graph { states, edges, .. } } {
    assert states == bfs.states
    assert edges == bfs.edges
}
```

`verifier_tests.blood` proves the cross-checking contract end to end:

- the `leave`, `inventory`, and `order_payment` fixtures explore exhaustively with matching state/edge counts on both explorers;
- a mutant `inventory` model whose reject constraint is weakened (`when stock < 0` replaced by `when stock > 0`) fails on **both** explorers with the same violation ID and equal-length counterexample traces (`verify.Proof.Violated` carrying a `verify.Witness.Trace`);
- tight bounded profiles (`max_states: 2` or `max_depth: 1`) set `cutoff: true` and `exhausted: false` — a bounded result is never mislabeled exhaustive;
- a vacuous profile whose roles enable no transition (`roles: ["nobody"]`) sets `zero_transitions: true` with `edges == 0` and `states == 1`, so vacuity is reported honestly instead of looking like a proof.

### Deterministic scenarios

`ScenarioGenerator.generate(ir, profile, report)` derives scenario descriptors from a `BfsResult`. `ScenarioKind` is `Reachability`, `Boundary`, `Counterexample`, or `Acceptance`. A `Scenario` carries `id`, `kind`, `target`, `profile_id`, and expectation text.

Scenarios are deterministic summary descriptors — for the `inventory` fixture the generator emits exactly 2 reachability, 2 boundary, and 1 acceptance scenario (0 counterexamples for the good model, 1 for the mutant). They are inputs to human review, target test authoring, or future test emitters — **not** executable target test files in themselves.

### Seeded property-based testing & strict tape replay

Beyond graph exploration, `pkg/verify`'s seeded property checker tests randomized inputs directly against `Interpreter.step`. The canonical example from `verifier_tests.blood` checks that no `deplete` input draw may violate the inventory invariant:

```blood
priv fn VerifyTestFixtures.inventory_deplete_outcome_violates(ir: SemanticIr, draw: i64) -> bool {
    let state = FiniteExploration.initial_state(ir)
    let cmd = Command.new("deplete")
    cmd.args.insert("stock", .Int(draw))
    match Interpreter.step(ir, state, cmd, StepEnv.new("any")) {
        .InvariantViolated { .. } => true,
        _ => false,
    }
}

// the good model passes 200 seeded trials
let good = verify.check(name: "inventory-deplete-good", seed: 494u64, trials: 200u64, shrink_replays: 512u64) { mut t =>
    let draw = t.uint_span(0u64, 2u64).to_i64() - 1
    !VerifyTestFixtures.inventory_deplete_outcome_violates(good_ir, draw)
}
assert good is verify.Proof.Sampled { .. }
```

When the same property runs against the mutant model, verification fails with a shrunk, replayable witness:

```blood
if bad is verify.Proof.Violated { witness, .. } {
    if witness is verify.Witness.Tape { witness: tw } {
        if tw.origin is verify.WitnessOrigin.Trial { draws, token, .. } {
            // token is a stable `bt1_...` witness token identifying the shrunk tape
            assert token is .Some(_)
            // strict tape replay reproduces the violation byte-for-byte:
            let tape = std.Tape.replaying_strict(draws)
            let draw = tape.uint_span(0u64, 2u64).to_i64() - 1
            assert VerifyTestFixtures.inventory_deplete_outcome_violates(bad_ir, draw)
            // and the replay consumed the tape exactly, with nothing left over
            assert std.tape.check_exact(tape) is .None
        }
    }
}
```

The workflow is: capture the `bt1_...` token and shrunk `draws` from a `verify.Witness.Tape`, then reproduce the exact failure deterministically with `std.Tape.replaying_strict(draws)`, validating full consumption with `std.tape.check_exact`. Note honestly that seeded property tests are currently authored per model or per slice directly against `pkg/verify` — there is no generic `PropertyRunner` library wrapper yet.

---

## Reference Code Emission (`RefEmitter`)

`RefEmitter.emit(ir, prefix)` compiles the supported fragment of a `SemanticIr` into a deterministic, compilable, standalone Blood module — the reference implementation of the model's behavior. The generated source is real Blood code: it can be checked, tested, and diffed like any hand-written module, and `src/semantics/leave_ref.blood` is the checked-in example artifact for the `leave` fixture. The `prefix` argument namespaces every emitted symbol so several generated modules can coexist in one package.

`EmittedReference` carries:

| Field | Meaning |
|---|---|
| `blood_source` | Deterministic generated Blood source |
| `source_map` | emitted-line to source-construct mappings |
| `source_digest` | model source digest |
| `semantic_digest` | semantic fingerprint digest |
| `coverage` | emitted coverage notes |

### What the emitted module contains

Using the `leave` fixture with prefix `"leaveref"`, the emitted module contains:

1. **Digest header comments** pinning the exact model revision:

```blood
// generated by RefEmitter — deterministic reference module; do not edit by hand
// source_digest: c58ab247e39ca29c1df576a538ce88319e1080222f9b3cfb1b728c2fdd732fa4
// semantic_digest: 5a3ea708f252054103c80918e66f40796b3b09e00585b94a0794b3d59d521678
```

2. **A typed `<prefix>State` struct** with one `str` lifecycle field per flow plus one typed field per entity field:

```blood
pub struct leaverefState {
    pub leaveflow: str,
    pub id: str,
    pub note: str,
}
```

3. **A three-variant `<prefix>StepOutcome` enum** (`Accepted { state }`, `Rejected { code, reason }`, `InvariantViolated { invariant_id, message }`) matching `Interpreter.step`'s exact outcome distinction, plus a `<prefix>InvariantIssue` struct.

4. **`<prefix>_initial() -> <prefix>State`** constructing the initial state with each flow at its declared initial state and scalar defaults.

5. **Typed `ref_input_<field>(cmd, env, cur)` helpers** implementing the interpreter's input-resolution chain: command argument first, then step-environment input, then the current value fallback, each type-checked against the field's `RuntimeVal` variant.

6. **`<prefix>_invariant_check(s) -> Option<<prefix>InvariantIssue>`** compiling parseable field constraint expressions into direct Blood boolean checks with interpreter-exact invariant IDs — for the `inventory` fixture the emitted code contains literally `if !((s.stock) >= (0))` guarding invariant `"entity:InventoryItem.stock:constraint0"`, iterating entities/fields/constraints in the same order as `Interpreter.check_invariants`.

7. **`<prefix>_step(s0, trigger, role, cmd, env) -> <prefix>StepOutcome`** unrolling the interpreter's transition selection by trigger or ID and source state. Role guards compile to `role == "..."` disjunctions; invariant failure is reported as `InvariantViolated` with the interpreter's exact invariant ID — never collapsed into `Rejected`.

8. **A line-level `Vec<SourceMapEntry>`** mapping emitted line ranges back to `.modelhike` source byte spans (`emitted_start_line`/`emitted_end_line`, construct identifier, `source_id`, `start_byte`/`end_byte`), so every generated function and transition traceably points into the authored model text.

### Emission usage

```blood
let ir = VerifyTestFixtures.lower_fixture("leave.modelhike", text)
let reference = RefEmitter.emit(ir, "leaveref")

assert reference.source_digest.len() == 64
assert reference.semantic_digest.len() == 64
// for the leave fixture the only coverage note is the honest domain restriction:
assert reference.coverage[0] == "unsupported:entity:LeaveRequest.id:required-invariant-not-emitted"
```

Emission is fully deterministic: emitting the same IR twice with the same prefix yields byte-identical `blood_source` — which is exactly why `leave_ref.blood` can be a checked-in artifact asserted equal to fresh emission in tests.

### Behavioral equivalence proof

`ref_emitter_tests.blood` proves the compiled reference module is behaviorally equivalent to the interpreter: across all **48** two-step `(trigger, trigger, role)` sequences over the leave action space (4×4 trigger pairs × 3 roles including a non-privileged `"stranger"`), `leaveref_step` and `Interpreter.step` must agree exactly — same lifecycle states on acceptance, same `code`/`reason` strings on rejection, same invariant IDs/messages on violation. A second test audits the compiled inventory constraint against `Interpreter.check_invariants` across the bounded integer domain and confirms the interpreter surfaces the breach with the same invariant ID shape the emitter compiles.

### Supported vs. unsupported emission boundaries

| Construct | Emission support |
|---|---|
| `type:integer` fields | emitted as `i64` |
| `type:bool` fields | emitted as `bool` |
| `type:string` / `type:id` fields | emitted as `str` |
| Flow lifecycles, state checks, role guards | fully emitted |
| Guard/constraint expressions over `LitInt`, `LitBool`, `LitStr`, `Field`, `Input`, `Not`, `BinOp` | compiled to Blood expressions |
| Rules and decision tables | **not emitted** — recorded as `unsupported:<rule-id>:rules-are-interpreted-not-emitted` (rules are interpreted semantics, not reference code yet) |
| `required` field invariants | **not emitted** — the typed reference state always carries every field, so the absent-field invariant is trivially satisfied; recorded as `unsupported:<entity>.<field>:required-invariant-not-emitted` |
| `valid_values` invariants | **not emitted** — recorded as `unsupported:<entity>.<field>:valid-values-invariant-not-emitted` |
| `LitNull`, `InSet`, `IsPresent`, `RoleIn`, `Conditional`, `Opaque` expressions | not compilable — recorded as `unsupported:...:guard-expression` / `constraint-expression` coverage |
| Non-scalar or collection field types | not emitted as typed fields — recorded as `unsupported:<entity>.<field>:type:<type-id>` |

When any field constraint fails to compile, the emitter also records `unsupported:<prefix>:partial-invariant-coverage` so consumers know the invariant check is incomplete. Every gap is explicit in `EmittedReference.coverage` — nothing is silently approximated.

Note also what the emitter does **not** produce: it emits a standalone reference module, not an auto-generated `verify.Model` wrapper — the `verify` integration is `IrVerifyModel` over the interpreted IR, which is kept independent so the two cross-check each other.

---

## Behavioral diffing

`BehavioralDiff.compare(old_ir, new_ir, profile)` compares two semantic IR revisions by exploring **both** under a single shared `FiniteProfile` and comparing reachable states, edges, and invariant-violation IDs.

`DiffVerdict` variants:

| Verdict | Meaning |
|---|---|
| `Identical` | No behavioral difference found under the profile |
| `Changed` | A behavioral witness was found — the report carries the witness action path and detail |
| `Unknown` | Exploration hit a cutoff, so equivalence cannot be decided within this profile |
| `Incomparable` | Defined for inputs that are not meaningfully comparable (reserved for future profile/schema mismatch checks; `compare` does not currently produce it) |

`DiffReport` includes verdict, witness action IDs/details, old/new state counts, and structured `ChangeReviewQuestion` values. Each question has `topic`, `question`, `old_detail`, and `new_detail`, making differences reviewable rather than reducing them to a binary pass/fail. Because both sides are explored under the same bounded profile, a `Changed` verdict comes with a concrete witness path through the action space; an `Identical` verdict is always implicitly scoped to the chosen profile.

---

## Target conformance

`TargetKind` variants:

```text
TypeScriptNode, JavaSpring, ReactWeb,
SqlitePersistence, MongoPersistence, BloodReference
```

`ConformanceVerdict` variants:

```text
Pass, Violated, NotRun, Error
```

`ConformanceReport` captures fixture, target, verdict, command, exit code, stdout/stderr hashes, observed/matched steps, first mismatch step, and detail text.

### Node.js harness

`ConformanceHarness.emit_js_harness(ir)` emits a self-contained JavaScript harness implementing the fixture semantics. If the IR uses constructs outside the supported emission fragment, the harness is empty and the verdict is honestly `NotRun` with detail `"ir uses constructs outside the supported target emission fragment"` — never a fake pass.

`ConformanceRunner.check_node(fixture, ir, events, workdir)` writes the harness plus an encoded `events.txt` into the workdir and executes it through the **real installed `node` binary** (`needs { std.sys.Fs, std.sys.Process }`). `check_node_source` is the mutation-control entry point: it accepts explicit harness source/name so tests can inject deliberately broken harnesses and prove the runner catches them. Event traces are `ConformanceEvent { trigger, role, input_names, input_values }`.

Differential checking compares every target-observed step line byte-for-byte with `ConformanceHarness.interpreter_expectations` — the reference `Interpreter`'s expected outcomes for the same event sequence. Reports hash stdout/stderr rather than relying on platform-specific formatting.

### Honest scope notes

- Only `TypeScriptNode` has an implemented runner today. `JavaSpring`, `ReactWeb`, `SqlitePersistence`, and `MongoPersistence` are declared target kinds but unprovisioned — there is no conformance path for them yet.
- The check exercises an IR-emitted **standalone** JavaScript harness, not a live deployed NestJS/Spring Boot server, and not multi-connection concurrent database transactions.
- This is evidence level 3: conformance of one target execution to the IR, orthogonal to whether the model itself is valid (level 2).

---

## Runtime monitoring

`RuntimeMonitor.new(ir)` creates a monitor initialized at the IR initial state. It ingests runtime events and checks them against reference semantics.

`MonitorEvent` fields:

```text
event_id, seq, actor_role, action,
input_names, input_values, redacted_fields
```

`MonitorStatus` variants:

| Variant | Meaning |
|---|---|
| `Applied` | Event applied in order |
| `Duplicate` | Event ID already seen |
| `Buffered` | Future sequence buffered pending missing events |
| `UnknownGap { expected_seq, observed_seq }` | Sequence gap beyond buffer handling |
| `Violation { detail }` | Semantic invariant/transition violation witness |

The monitor performs event-ID deduplication, bounded out-of-order buffering, sequence gap detection, transition checking, and invariant witness recording. `max_buffer` bounds retained out-of-order events.

### Checkpoints

`RuntimeMonitor.to_checkpoint_json(mon)` serializes monitor state as canonical JSON. `RuntimeMonitor.from_checkpoint(ir, raw)` restores it. Checkpoint restoration is intentionally scoped to the exact shape emitted by the serializer; malformed or incompatible input falls back to a safe initial monitor state rather than guessing.

Checkpoints let long-running services persist monitor progress without serializing implementation internals or trusting unverified event replay order.

**Scope note:** the monitor is a pure in-memory component with JSON checkpointing. No production service log/event collector adapter is wired yet — hosts feed events in explicitly.

---

## Source-linked business documentation

`BusinessDocGenerator.generate(ir)` produces `BusinessDocBundle`:

| Field | Meaning |
|---|---|
| `markdown` | Human-readable business semantics document |
| `traceability_json` | Machine-readable construct/source traceability |
| `opaque_notes` | Notes for expressions or constructs not fully lowered |

The generated documentation links flows, rules, constraints, coverage, and source locations. Opaque semantics are explicitly disclosed instead of being paraphrased as verified behavior.

---

## Evidence and strict gate policy

### Evidence identity

`EvidenceIdentity` hashes every dimension that can affect a verdict or artifact:

```text
source, ir, blueprints, profile, engine, blood, target, adapter,
environment, scenarios, independent_fixtures, policy
```

`EvidenceIdentity.all_hashed` verifies that every component is a hash-shaped value. `to_json_value` produces canonical evidence identity JSON.

### Evidence bundle

`EvidenceBundle` contains:

- `identity: EvidenceIdentity`;
- `results: Vec<CheckRecord>`;
- `coverage: Vec<CoverageRecord>`.

`CheckRecord` captures check ID/kind/status/scope/completeness/initial-state count and raw evidence file hashes. `CoverageRecord` captures whether a source construct is supported, the reason when unsupported, and exact source byte linkage.

`canonical_json()` gives stable byte encoding for signatures, digests, and comparisons.

### Policy and artifacts

`GatePolicy` contains `PolicyRequirement` values plus required coverage IDs. `GatePolicy.digest()` fingerprints the canonical policy. `ArtifactsBundle` records artifact file family, path, SHA-256, origin IDs, and status under an evidence identity.

`policy.evaluate(expected, bundle, root)` is fail-closed. It validates identity equality, hash shape, required checks, allowed statuses, coverage requirements, evidence path safety, and file hashes. `GateDecision.is_allowed()` is true only when every requirement passes.

`TraceWitness` and `WitnessStep` encode machine-checkable counterexample/acceptance traces with action, actor, arguments, environment, outcome, and before/after state JSON.

### Strict publication

`src/pipeline/strict_publish.blood` connects evidence to artifact publication. `StrictPublisher.publish(plan, staging_dir, dest, policy, identity, bundle, evidence_root)`:

1. stages the rendered `ArtifactPlan` into a staging directory (`StrictPublisher.stage` → `StagedPlan`);
2. computes the `candidate_digest` over staged entries and `rehash`es the staged files from disk, so the hashed content is what is actually on disk rather than what memory claims;
3. evaluates the `GatePolicy` against the supplied evidence fail-closed;
4. only when authorized, promotes staged files to the destination (`StrictPublisher.promote`, or `publish_authorized` for pre-authorized staged plans), returning a `PublishOutcome`.

Publication is therefore never a raw write: it is the terminal step of an evidence-authorized pipeline.

---

## Incremental caching and artifact manifests

`CacheKey` combines six digests:

```text
source_digest, semantic_digest, blueprint_digest,
profile_digest, engine_digest, policy_digest
```

`CacheKey.digest` hashes a labeled canonical concatenation of all six dimensions.

`IncrementalCache` is intentionally small and safe:

- `store(key, payload)` stores payload plus its SHA-256;
- `lookup(key)` rehashes the cached payload before trusting it;
- corrupted entries are evicted and reported as misses;
- `len()` counts live entries.

This means cache corruption can cause recomputation but never stale or altered payload use. **Scope note:** the cache is a pure in-memory content-addressed structure; it is not yet wired into CLI disk caching.

`ArtifactManifestBuilder` accumulates artifact file records by family/path/digest. `ArtifactManifestBuilder.all_families()` exposes the canonical family list `["reference", "exploration", "target", "scenarios", "property", "conformance", "monitor", "business-doc", "report", "diff"]`, `families_present()` reports what was accumulated in canonical order, and `build(identity)` creates an `ArtifactsBundle` for evidence.

---

## Pipeline orchestration verification

`orchestration.blood` models the publication pipeline itself as a finite `verify` model — evidence level 1, the compiler/pipeline's own correctness.

### Phases

`OrchPhase` has exactly 12 variants:

```text
Idle, Snapshotted, Parsed, Resolved, Lowered, Verified,
RenderStaged, ConformanceChecked, Authorized, Published,
Cancelled, Crashed
```

### Actions

`OrchAction` has exactly 13 variants:

```text
Snapshot, SnapshotDry, Parse, Resolve, Lower, Verify,
StageRender, CheckConformance, Authorize, Publish,
EditSource, Cancel, Crash
```

### State and invariants

`OrchState` tracks:

```text
phase, proof_fresh, writes, dry_run, rolled_back
```

The good model enforces ordered phase progression. Publication requires:

1. `Authorized` phase;
2. fresh proof (`proof_fresh`);
3. not a dry run.

Source edits invalidate proof freshness. Crashes roll back writes. The checked invariants reject:

- publishing with a stale proof (`published-with-stale-proof`);
- dry-run writes (`dry-run-wrote-artifacts`);
- crash states with writes but no rollback (`crash-without-rollback`).

`GoodOrchestrationModel` is the intended model. `BadOrchestrationModel` is a deliberate negative-control mutation that skips stale-proof and dry-run protection on publish and omits rollback on crash. Comparing their verification results demonstrates that the orchestration invariants are capable of catching real lifecycle mutations. `OrchState.replay_bad(trace)` independently replays mutant traces for witness audit.

**Scope note:** the model covers a single pipeline lifecycle with edit/crash/cancel interference — `OrchState` carries one phase and no request identity, so multi-request interleaved concurrency (two overlapping pipeline runs competing over one output tree) is not part of the model.

---

## Implementation status & current boundaries

| Area | Status |
|---|---|
| Canonical IR lowering of entities, flows, guards, roles, constraints | Implemented & verified |
| Reference interpreter (`Interpreter.step`, invariant checking) | Implemented & verified |
| Dual-explorer finite verification (`IrVerifyModel` × `BfsExplorer` cross-check) | Implemented & verified on `leave`, `inventory`, `order_payment` fixtures |
| Mutant detection with matching counterexample traces on both explorers | Implemented & verified |
| Bounded-cutoff honesty (`cutoff`/`exhausted`) and vacuity detection (`zero_transitions`) | Implemented & verified |
| `RefEmitter` typed state/lifecycle/role-guard/scalar-constraint emission | Implemented for the bounded scalar fragment; behavioral equivalence proven over all 48 two-step sequences |
| `RefEmitter` rules, decision tables, `required`/`valid_values` invariants, rich expressions, collection types | Not yet emitted — explicit coverage notes instead |
| Seeded property-based testing with strict tape replay | Implemented & verified per model/slice in tests; no generic `PropertyRunner` wrapper yet |
| Deterministic scenario generation | Implemented as summary descriptors; not executable target test files |
| Node.js target conformance via real `node` subprocess differential checking | Implemented for the IR-emitted standalone harness fragment |
| `JavaSpring` / `ReactWeb` / `SqlitePersistence` / `MongoPersistence` conformance | Declared target kinds, unprovisioned — no runner implemented |
| Live deployed-server and multi-connection concurrent-DB conformance | Not yet implemented / future scope |
| Behavioral diffing with witness paths and change-review questions | Implemented for bounded same-profile comparison |
| Runtime monitoring with dedup, buffering, gap detection, checkpoints | Implemented as a pure in-memory component; no log/event collector adapter wired yet |
| Evidence bundles, fail-closed gate policy, strict publication staging/rehash/promotion | Implemented & verified |
| Incremental cache | Implemented as a pure in-memory content-addressed cache; not wired into CLI disk caching |
| Orchestration lifecycle verification with negative-control mutant | Implemented for single-pipeline lifecycle with edit/crash/cancel interference |
| Multi-request orchestration concurrency | Not yet implemented / future scope |
| Temporal/liveness properties beyond finite invariants | Not yet implemented / future scope |
| CLI subcommands for verification, diffing, conformance, and reference emission | Not yet implemented — library APIs plus `CoreDevTester` and the `wasm-playground` verification subset today |

---

## End-to-end verification flow

```blood
let loaded = InlineModelLoader.single("leave.modelhike", text).load()
let ms = HydrateModelsPass.hydrate(ModelFileParser.parse_loaded(loaded.clone()))
let ir = SemanticLowerer.lower(ms, move loaded)

let bounds = Vec.new<DomainBound>()
let profile = FiniteProfile {
    max_states: 200,
    max_depth: 30,
    domain_bounds: move bounds,
    roles: ["employee", "manager"].to_vec(),
    profile_id: "example-v1",
}
let bfs = BfsExplorer.explore(ir, profile)

if bfs.violation_id.is_empty() {
    let reference = RefEmitter.emit(ir, "verified")
    let docs = BusinessDocGenerator.generate(ir)
    // attach bfs, reference digests, docs, and coverage to evidence
}
```

Recommended order for a high-assurance host:

1. parse/hydrate/validate the model;
2. lower to IR and inspect coverage;
3. explore with an explicit finite profile (both explorers where assurance matters);
4. emit/reference-test supported behavior;
5. compare target behavior with `ConformanceRunner` where applicable;
6. generate business documentation and scenarios;
7. assemble evidence and artifact manifests;
8. evaluate `GatePolicy` before strict publication;
9. monitor deployed event streams with `RuntimeMonitor` and checkpoint progress.

Every stage uses digests and source linkage so later evidence can prove exactly what was verified.
