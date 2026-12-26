# Pipeline and Diagnostics

The pipeline compiles source input into a deterministic artifact plan and optionally persists it. Its conceptual flow is:

```text
Load -> Parse -> Hydrate -> Annotations -> Validate -> Render -> Persist
```

The package exposes these as composable operations rather than hiding them behind one monolithic compiler call. Hosts can stop after validation, inspect the model, render in memory, or add strict evidence-gated publication.

---

## Pipeline data flow

| Stage | Primary API | Input | Output |
|---|---|---|---|
| Load | `InlineModelLoader.load` / `InputResolver.load_file_or_directory` | text or host path | `LoadedInput` |
| Parse | `ModelFileParser.parse_loaded` | `LoadedInput` | initial `ModelSpace` |
| Hydrate | `HydrateModelsPass.hydrate` | `ModelSpace` | linked/classified `ModelSpace` |
| Annotations | `PassDownAndProcessAnnotationsPass.run` | `ModelSpace` | annotation-processed `ModelSpace` |
| Validate | `ValidateModelsPass.validate` | `ModelSpace`, `LoadedInput` | `Vec<Diagnostic>` |
| Render | `GenerateCodePass.render_container` / `render_inline` | `ModelSpace`, blueprint | `ArtifactPlan` |
| Persist | `Publisher` / `StrictPublisher` / `PersistArtifactsPass` | `ArtifactPlan` | host writes or dry-run result |

### `PipelineConfig`

`PipelineConfig` is the host-facing configuration record:

| Field | Meaning |
|---|---|
| `blueprint_name` | Optional blueprint override/name |
| `containers` | Selected container names |
| `system_views` | Selected system views |
| `output_path` | Optional output root |
| `local_blueprints_path` | Optional local blueprint root |

Builder-style methods are `new`, `with_blueprint`, `with_containers`, `with_system_views`, `with_output_path`, and `with_local_blueprints_path`.

### Debug recording

`DebugRecorder` captures ordered `DebugEvent` values and diagnostics. `DebugEvent` variants are:

- `Parse { object_name }`
- `Hydrate { object_name }`
- `Validate { diagnostic }`
- `Note { message }`

`DebugRecorder.record_diagnostic` records both the flat diagnostic list and a `Validate` event.

`ModelSnapshot.from_space(ms)` is a compact count snapshot with `container_count`, `module_count`, `entity_count`, and `dto_count`.

---

## Hydration

`HydrateModelsPass.hydrate(move ms)` performs model linking and normalization. Its observable responsibilities include:

1. resolving container module members to module IDs;
2. classifying artifacts with `classify_entity` and `classify_dto`;
3. assigning deterministic default module listener numbers while preserving explicit `(port=...)` attributes;
4. resolving mixin properties into consuming entities/DTOs;
5. normalizing API and reference metadata;
6. linking owned objects into module arena ID lists.

Useful public helpers:

| Helper | Purpose |
|---|---|
| `HydrateModelsPass.microservice_port(index)` | Deterministic default listener number for microservice-style modules |
| `HydrateModelsPass.classify_entity(entity)` | Computes `ArtifactKind` for entity-like objects |
| `HydrateModelsPass.classify_dto(dto)` | Computes `ArtifactKind` for DTO-like objects |
| `HydrateModelsPass.resolve_module_for_container(ms, container)` | First module resolution for a container |
| `HydrateModelsPass.resolve_modules_for_container(ms, container)` | All module resolutions for a container |
| `HydrateModelsPass.find_mixin_property(ms, mixins, name, givenname)` | Mixin property lookup |

Hydration is deterministic: default listener assignment derives from the stable module index/order, and explicit module attributes win over defaults.

---

## Annotation pass-down and API generation

`PassDownAndProcessAnnotationsPass.run(move ms)` processes annotations attached to containers, modules, entities, DTOs, and attached sections. It passes applicable annotations down to owned objects and materializes standard or custom `Api` values.

Important behavior:

- `@ apis:: none` suppresses default CRUD API generation for the target object.
- Valid standard annotations produce combinations of create/list/get-by-id/update/delete APIs.
- Custom list/get/logic annotations produce `CustomList`, `CustomGet`, or `CustomLogic` APIs.
- Push annotations produce `PushData` or `PushDataList` API entries.
- Invalid or unrecognized annotation lines are preserved so validation can emit precise `E615` diagnostics.

Individual object transforms are exposed as `process_entity` and `process_dto`.

---

## Validation

`ValidateModelsPass.validate(ms, move input)` performs syntax-oriented validation over the original input plus semantic validation over the hydrated model. `ValidateModelsPass.syntax_errors(loaded)` exposes only the syntax-oriented pass.

Validation categories include:

- unresolved type and reference targets;
- unresolved `@` named expressions/constraints;
- unresolved container module references;
- duplicate normalized type/property/method names;
- identity marking mistakes;
- invalid property/method/derived-property syntax;
- malformed API annotations, mappings, custom API properties, hierarchy lines, and API section lines;
- extended DSL structural warnings;
- CodeLogic same-depth continuation ownership.

Diagnostics carry severity, optional stable code, human message, source span when known, and machine-actionable suggestions. Lookup failures use edit-distance suggestions (`DidYouMean`) and deterministic available-option lists (`AvailableOptions`).

---

## Diagnostic code catalog

Severity is part of each emitted `Diagnostic`, not encoded in the code prefix alone; all `W*` entries below are warnings and all `E*` entries are errors in current emitters.

| Code | Severity | Meaning / emitter |
|---|---|---|
| `W201` | warning | Template condition resolved to nil and is treated as false; emitted during expression/conditional evaluation in scripting |
| `W202` | warning | Variable assignment cleared because the expression resolved to nil; emitted by `set` handling |
| `W301` | warning | Type or reference target on a property was not found; covers normal, reference, extended-reference, and multi-reference targets |
| `W302` | warning | Unresolved `@Name` default-expression or constraint reference |
| `W303` | warning | Container `+ module` reference could not be resolved |
| `W304` | warning | Duplicate normalized type name |
| `W305` | warning | Duplicate property name within one type |
| `W306` | warning | Duplicate method name within one type |
| `W307` | warning | Container is missing `#blueprint(name)` and is skipped for generation |
| `W308` | warning | Type has `id`/`_id` but no primary-key marker or ID type, so it is treated as embedded |
| `W620` | warning | Extended DSL structure problem, such as missing initial flow transition, unknown flow state, unparseable infra-node header, or related flow/rules/config/printable structure |
| `W621` | warning | Unexpected virtual-group body line; expected a pipe body line or closing fence |
| `E101` | error | Blueprint is missing required entry-point `main.ss` |
| `E603` | error | Custom list/get API references a property the entity or DTO does not expose |
| `E604` | error | Invalid `@ list-api` mapping component; a nonempty component must split into exactly two nonempty `->` parts |
| `E605` | error | Invalid property declaration |
| `E606` | error | Invalid method declaration/signature |
| `E607` | error | Invalid DTO derived-property declaration |
| `E614` | error | Invalid hierarchy line inside a hierarchy attached section |
| `E615` | error | Invalid annotation line or unrecognized annotation |
| `E617` | error | Invalid API line inside an APIs attached section |
| `E618` | error | Invalid CodeLogic same-depth ownership or standalone continuation/sub-statement |
| `E620` | error | Named constraint reference appears outside the `{ ... }` constraint block |
| `E621` | error | Tag written with empty parentheses, `#tag()`; remove parentheses or supply an argument |

Notes:

- `E604`, `E614`, and `E617` are emitted with string literals in the validator rather than centralized constants; the remaining common constants are defined in `src/foundation/diagnostic.blood`.
- `W307` uses a synthetic `App-State` source identity because the missing tag is a generation-selection problem rather than one authored model line.
- Scripting can also emit uncoded diagnostics for hard template errors such as missing imports or unrecognized statements.

---

## Rendering and `ArtifactPlan`

`ArtifactPlan` is the deterministic in-memory output of rendering:

| Field | Meaning |
|---|---|
| `artifacts` | Generated files/content |
| `diagnostics` | Render warnings/errors |
| `shell_commands` | Pending commands recorded from `run-shell-cmd` |
| `aborted` | Whether a hard scripting error aborted rendering |

Helpers:

- `ArtifactPlan.sorted_artifacts()` — lexicographic path order;
- `ArtifactPlan.paths()` — sorted artifact paths;
- `ArtifactPlan.tree()` — ASCII/Unicode directory tree with no trailing newline;
- `ArtifactPlan.add_prefix(prefix)` — deterministic path prefixing for container output folders.

### `GenerateCodePass`

| API | Behavior |
|---|---|
| `render_container(ms, container_id, bundle)` | Render using a `BlueprintAssetBundle`; shell commands disabled |
| `render_container_with_shell(ms, container_id, bundle, allow_shell)` | Same, with opt-in recording of shell commands |
| `render_inline(ms, container_id, snapshot)` | Render an `InlineBlueprintSnapshot` without adding the container output-folder prefix |
| `output_folder_suffix(container)` | `#output-folder(name)` value or normalized container name |
| `GenerateCodePass.w307(container, available)` | Construct the missing-blueprint warning with suggestions |

The render context seeds:

- `@container` for ordinary containers;
- `@composite-container` for containers where `is_composite()` is true;
- `@mock` as the mock-data marker;
- `working_dir` initialized to `/`;
- all `main.tconfig` entries as string variables.

Using the wrong container binding produces scripting diagnostics. Normal container rendering prefixes artifact paths with `output_folder_suffix`; inline rendering intentionally does not.

Artifacts recorded before `fatal-error` or `stop-render` follow the scripting context's error/discard semantics: hard errors abort the render and the plan's `aborted` flag reflects that state; ordinary warnings do not discard artifacts.

---

## Lenient publication: `Publisher`

`Publisher` is the direct artifact writer for hosts that accept ordinary generation semantics.

```blood
let publisher = Publisher.new("out", false)
let written = publisher.publish(plan)?
```

Path validation is lexical and strict. `Publisher.valid_artifact_path(path)` rejects:

- empty paths;
- leading `/` (host-absolute paths);
- NUL bytes;
- empty, `.`, or `..` path components.

`resolve_target` folds symlinks in existing path prefixes and verifies containment under the output root. `publish` first validates every artifact, then writes in sorted order through `std.sys.AtomicFile`. If any write fails, files written by that invocation are removed. In `dry_run` mode it validates all paths and writes nothing.

`PublishError` variants are `InvalidPath(str)` and `IoFailure(str)`.

### Shell commands

Template `run-shell-cmd` statements do not execute during rendering. With shell support enabled they are recorded as `PendingShellCommand` values. Only `PersistArtifactsPass.run_shell_commands(plan, output_root)` executes them, explicitly requiring filesystem and process capabilities. Each command runs through `/bin/sh -c` in the resolved output working directory and returns `ShellCommandResult { command, working_dir, exit_code, stdout, stderr }`. Hosts that do not opt in never execute blueprint shell commands.

---

## Strict staged publication: `StrictPublisher`

`StrictPublisher` is separate from lenient publication. It implements:

```text
stage -> fail-closed gate authorization -> pre-promotion rehash -> promote
```

There is no automatic fallback to lenient publication.

### API and data types

| API/type | Role |
|---|---|
| `StrictPublisher.stage(plan, staging_dir)` | Validate and write all artifacts into an isolated staging directory |
| `StrictPublisher.candidate_digest(entries)` | SHA-256 over sorted `path:digest` lines |
| `StagedPlan` | `staging_dir`, `candidate_digest`, `paths` |
| `StrictPublisher.rehash(staged)` | Re-read staged files and recompute the candidate digest |
| `StrictPublisher.promote(staged, dest)` | Copy staged files to destination with rollback on failure |
| `StrictPublisher.publish(...)` | Full strict pipeline including evidence gate evaluation |
| `StrictPublisher.publish_authorized(staged, dest)` | Post-authorization rehash and promotion path |
| `PublishOutcome` | `Published`, `GateDenied`, `TamperDetected`, or `IoFailed` |

`publish` evaluates `policy.evaluate(identity, bundle, evidence_root)` before any destination write. If authorization is denied, no destination write occurs. After authorization, `publish_authorized` rehashes every staged file. A mismatch returns `TamperDetected` and prevents promotion, protecting against time-of-check/time-of-use modification. Only byte-identical staged content is promoted.

### Selecting a publisher

Use `Publisher` when:

- the host is an interactive or development generator;
- no evidence authorization boundary is required;
- dry-run path validation plus ordinary atomic file writes are sufficient.

Use `StrictPublisher` when:

- generated output is a controlled release artifact;
- evidence identity, coverage, checks, and policy must authorize publication;
- tamper detection between staging and promotion is required.

---

## Error handling guidance

1. Parse and hydrate first; do not render if syntax errors are present.
2. Treat validation errors as generation blockers and warnings as host-policy decisions.
3. Inspect `ArtifactPlan.diagnostics` even when artifacts exist.
4. Treat `ArtifactPlan.aborted` as a hard failure.
5. Validate output paths before publishing and prefer dry-run publication for previews.
6. Keep shell execution disabled unless the host has explicitly opted in and sandboxed the output tree.
7. For controlled publication, evaluate evidence through `StrictPublisher` rather than writing artifacts first and checking afterwards.

---

## Minimal orchestration example

```blood
let input = InlineModelLoader.single("helpdesk.modelhike", source).load()
let ms = PassDownAndProcessAnnotationsPass.run(
    move HydrateModelsPass.hydrate(move ModelFileParser.parse_loaded(input.clone()))
)
let diagnostics = ValidateModelsPass.validate(ms, move input)

if diagnostics.len() == 0 {
    let snapshot = InlineBlueprintSnapshot.new("example")
    snapshot.add_file("", "main.ss", "console-log \"ready\"")
    let plan = GenerateCodePass.render_inline(ms, ContainerId.new(0), snapshot)
    if !plan.aborted {
        let preview = Publisher.new("out", true)
        let _ = preview.publish(plan)?
    }
}
```

This example keeps rendering in memory and performs only a dry-run publish. A production host decides separately whether to use lenient or strict publication.
