# Architecture

`modelhike` is organized as a pure, deterministic compiler core surrounded by explicit host-effect boundaries. Most public APIs operate on in-memory text, model objects, template values, artifact plans, or Canonical Semantic IR. Only a small number of entry points declare filesystem, process, environment, or libc needs.

---

## Layer diagram

```text
                  ┌─────────────────────────────────────────────┐
                  │                 devtester                   │
                  │      CoreDevTester / CoreDevReport          │
                  └─────────────────────┬───────────────────────┘
                                        │
┌──────────────┐          ┌─────────────▼─────────────┐         ┌──────────────┐
│ playground   │          │          pipeline         │         │ conformance  │
│ adapter pkg  │          │ hydrate validate render   │         │ runner edge  │
│ blueprints   │          │ persist strict publishing │         └──────┬───────┘
└──────┬───────┘          └─────────────┬─────────────┘                │
       │                                │                              │
       │                     ┌──────────▼──────────┐                   │
       │                     │      scripting      │                   │
       │                     │ TemplateSoup engine │                   │
       │                     └──────────┬──────────┘                   │
       │                                │                              │
       └──────────────┐        ┌────────▼─────────┐          ┌─────────▼────────┐
                      │        │    modelling     │          │    semantics     │
                      │        │ ModelSpace / DSL │  ─────►  │ IR / interpreter │
                      │        └────────┬─────────┘          │ verifier / tools │
                      │                 │                    └─────────┬────────┘
                      │        ┌────────▼──────────────────────────────▼────────┐
                      └──────► │               foundation                     │
                               │ spans diagnostics JSON digest assets text    │
                               └───────────────────────────────────────────────┘
```

Dependencies point inward/upward only in the direction shown by the diagram: `src/foundation` has no model knowledge; `src/modelling` builds on foundation and `regex_builder`; `src/scripting` reads `ModelSpace`; `src/pipeline` orchestrates model, scripting, and artifact plans; `src/semantics` lowers a loaded model into IR and uses `verify`; `modelhike-blueprints/src/wasm` adapts the core into the deterministic playground wire protocol and WASM ABI.

---

## Pure core and effect boundaries

| Boundary | Public effectful entry points | Effects |
|---|---|---|
| Input loading | `InputResolver.load_file_or_directory(path)` | `std.sys.Fs` |
| Blueprint loading | `BlueprintAssetBundle.load_local_dir`, `BlueprintAggregator.add_local_root`, `BlueprintAggregator.bundle_named` | `std.sys.Fs` |
| Lenient publication | `Publisher.resolve_target`, `Publisher.publish` | `std.sys.Fs` |
| Shell execution | `PersistArtifactsPass.run_shell_commands` | `std.sys.Fs`, `std.sys.Process` |
| Strict publication | `StrictPublisher.stage`, `rehash`, `promote`, `publish`, `publish_authorized` | `std.sys.Fs` |
| Evidence gate validation | `RawEvidenceFile.is_safe_within`, `GatePolicy.evaluate` | `std.sys.Fs` |
| Target conformance | `ConformanceRunner.check_node`, `ConformanceRunner.check_node_source` | `std.sys.Fs`, `std.sys.Process` |
| Devtester executable | `main` in `devtester/dev_main.blood` | `std.sys.Env`, `std.sys.Fs`, `std.os.Libc` |
| Embedding generator | `main` in `tools/embed_dsl.blood` | `std.sys.Fs`, `std.os.Libc` |

Everything else is deliberately pure. In particular:

- `InlineModelLoader` and `ModelFileParser` accept source text rather than paths.
- `HydrateModelsPass`, `PassDownAndProcessAnnotationsPass`, and `ValidateModelsPass` transform or inspect `ModelSpace`.
- Template execution records artifacts into `GenerationContext`; it does not write files.
- `GenerateCodePass` returns `ArtifactPlan`; persistence is a separate caller decision.
- `run-shell-cmd` records pending commands by default and only executes through the explicit host-side persist API.
- `SemanticLowerer`, `Interpreter`, `BfsExplorer`, `BehavioralDiff`, `RefEmitter`, and `RuntimeMonitor` do not perform host I/O.

This separation is what lets the same core execute natively, in tests, and inside WebAssembly.

---

## Arena-indexed `ModelSpace` and typed IDs

`ModelSpace` is the central model database. Instead of embedding object graphs by pointer or deep-copying them into templates, it stores each kind of object in a typed arena vector. Relationships use typed IDs created by `ModelSpace.add_*` methods.

Typed IDs defined in `src/modelling/ids.blood`:

| ID type | Arena in `ModelSpace` |
|---|---|
| `SystemId` | `systems` |
| `VirtualGroupId` | `virtual_groups` |
| `InfraNodeId` | `infra_nodes` |
| `ContainerId` | `containers` |
| `ModuleId` | `modules` |
| `EntityId` | `entities` |
| `DtoId` | `dtos` |
| `FlowId` | `flows` |
| `RulesId` | `rules` |
| `UiViewId` | `ui_views` |
| `PrintableId` | `printables` |
| `ConfigId` | `configs` |
| `HierarchyId` | `hierarchies` |
| `AgentId` | `agents` |
| `ApiId` | `apis` |

Every ID wraps a `u64` index, exposes `index()` and `is_valid()`, and is comparable/hashable. `ModelSpace` provides typed accessors for every arena — `system_view`, `virtual_group_view`, `infra_node_view`, `container_view`, `module_view`, `entity_view`, `dto_view`, `flow_view`, `rules_view`, `ui_view_view`, `printable_view`, `config_view`, `hierarchy_view`, `agent_view`, and `api_view` — returning borrowed object views instead of cloning large object graphs.

`ParsedTypesCache` is the type-name index. It stores `TypeRegistration { name, normalized_name, artifact_kind, arena_index, is_dto }` entries in registration order and maintains a normalized-name lookup map. `ModelSpace.find_type` resolves user spellings, normalized names, and reference spellings such as `Ref@Customer` to the registration.

### Trait-driven per-type architecture

`src/modelling/model_contract.blood` defines compile-time contracts implemented alongside each model type:

- `ModelJson` (`to_json_value`) — lossless canonical JSON for every model struct, nested record, enum, typed ID, and `ModelSpace`.
- `ToTemplateValue` — materialized nested template records.
- `ModelWrapper` — one contract for all 18 wrapper structs (`SystemWrapper`, `VirtualGroupWrapper`, `InfraNodeWrapper`, `ContainerWrapper`, `ModuleWrapper`, `EntityWrapper`, `DtoWrapper`, `PropertyWrapper`, `MethodWrapper`, `ParamWrapper`, `ApiWrapper`, `FlowWrapper`, `RulesWrapper`, `UiViewWrapper`, `PrintableWrapper`, `ConfigWrapper`, `HierarchyWrapper`, `AgentWrapper`).
- `ModelType<Id>` — per-arena pipeline contract (`validate_into`, `lower_into`) implemented by all 15 arena types.
- `ModelBlockParser<T>` — uniform top-level block parser contract using static `can_parse_block` / `parse_block` methods.

`encode_arena_json<T: ModelJson>` requires only `ModelJson`; `validate_arena<Id, T>` and `lower_arena<Id, T>` require `Id: std.arena.Ordinal` and `T: ModelType<Id>`. `ModelSpace.validate_all` and `ModelSpace.lower_all` own the deterministic arena iteration order, so adding a new arena type is localized to `ModelSpace` plus the new type's own file. `TemplateValue` exhaustive dispatch requires every wrapper variant to implement `ModelWrapper`. Adding a new arena type therefore forces its JSON, validation, lowering, and wrapper implementations at compile time. `ModelSpace.to_json()` emits the lossless canonical document; `TemplateValue` variants carry wrapper structs rather than ad-hoc reference shapes, and each wrapper resolves its own template members. `HierarchyParser` implements `ModelBlockParser<Hierarchy>` for attached `# Hierarchy` sections via `parse_section`.

`ModelSpace.to_json_value` retains the fixed 20-field top-level document schema, while every arena collection delegates through `encode_arena_json`. Package-private `priv fn` helpers in `wrappers.blood`, `validate.blood`, and `lower.blood` are internal support functions (not model dispatch tables); Blood companion methods declared `priv fn Type.method` are file-private, so cross-file package-internal helpers use free `priv fn` visibility.

Benefits of the arena design:

- deterministic ordering for rendering and diagnostics;
- stable cross-module references without recursive ownership;
- lightweight template values containing IDs rather than copied entities;
- recursive module/submodule traversal without object cycles;
- cache- and evidence-friendly deterministic digests.

---

## `src/foundation/` modules

### `source_span.blood` — source positions

`SourceSpan` records:

```text
file, start_byte, end_byte, line, col, line_content, level
```

`line` and `col` are one-based for real source lines. `SourceSpan.empty()` is the sentinel for synthetic objects. `SourceSpan.merge(a, b)` combines spans, and `is_empty` distinguishes absence of meaningful source identity. Diagnostics and IR nodes retain spans so generated errors, evidence, documentation, and traceability point back to authored model text.

### `diagnostic.blood` — structured diagnostics

Core types:

- `DiagnosticSeverity`: `Error`, `Warning`, `Info`, `Hint`
- `SuggestionKind`: `DidYouMean`, `AvailableOptions`, `Note`
- `DiagnosticSuggestion`: `kind`, `message`, `replacement`, `options`
- `Diagnostic`: `severity`, optional `code`, `message`, optional `source`, `suggestions`

`Suggestions` delegates to `std.text.damerau_levenshtein` (byte-based, adjacent transpositions count as one edit) for matching through `closest_matches`, `did_you_mean`, `lookup_suggestions`, and `lookup_failure_message`. These helpers produce consistent messages such as "Did you mean ...?" and "available ..." option lists.

The diagnostic constants are centralized in this file. The complete semantic catalog is documented in [pipeline and diagnostics](pipeline-and-diagnostics.md#diagnostic-code-catalog).

### `canonical_json.blood` — deterministic JSON

`JsonValue` supports `Null`, `Bool`, `Int`, `Float`, `Str`, `Array`, and insertion-independent object fields represented as `Vec<JsonField>`.

- `encode_canonical()` emits compact single-line JSON with object keys sorted lexicographically and no whitespace.
- `encode_pretty()` emits deterministic two-space formatted JSON.
- `JsonObject` is a builder with `field`, `field_str`, `field_int`, `field_bool`, `field_opt_str`, and `build`.

Canonical encoding is used for fingerprints, evidence bundles, playground responses, and cross-runtime comparisons.

### `digest.blood` — SHA-256

`Digest.sha256_str(text)` and `Digest.sha256_bytes(bytes)` return lowercase hex SHA-256 digests. They are used for semantic/source fingerprints, artifact manifests, strict staged publication, and playground hashes.

### `text_util.blood` — naming transformations

`TextUtil` provides the naming primitives used by the parser and templates:

`to_camel`, `to_pascal`, `to_snake`, `to_kebab`, `to_upper_snake`, `capitalize_first`, `lowercase_first`, `pluralize`, and `singularize`. `TextUtil.slice` is the shared bounded byte-range slicing helper used by parsers and template code.

### `pluralizer.blood` — pluralization rules

`Pluralizer.apply(word)` applies ordered pluralization rules plus an uncountable-word list. `Pluralizer.rules()` and `Pluralizer.uncountables()` expose the deterministic rule tables used by the transformation.

### `regex_util.blood` — regex compilation helpers

`RegexUtil` centralizes the lenient compile/match boundary used by parser code: `compile_or_none`, `whole_match`, and `prefix_match` collapse regex construction or engine failure into `.None` so callers can treat an invalid pattern as a non-match without duplicating error-handling glue.

### `common_regex.blood` — shared lexical patterns

`CommonRegex` exposes reusable `regex_builder.Pat` fragments for whitespace, names, variables, object properties, integers, doubles, and string literals. The model parser builds on these common fragments instead of duplicating raw regex strings.

### `asset.blood` — blueprint and artifact content

`AssetContent` is either `Text(str)` or `Binary(Vec<u8>)`. `EmbeddedAsset` stores a relative path, mode bits, optional SHA-256, and content. Helpers expose byte length, borrowed text, executable-bit detection, and binary conversion.

`BlueprintAssetBundle` is a named vector of embedded assets with `list_paths`, `get_view`, and `has_file`. It is the in-memory representation consumed by the scripting engine.

### `src/embedding/` — bundled specifications

`src/embedding/dsl_embedded.blood` defines `DslSchema`, which contains:

```text
model_hike_dsl, code_logic_dsl, template_soup_dsl
```

`DslSchema.bundled()` returns the embedded canonical markdown. Both `src/embedding/dsl_embedded.blood` and `src/embedding/dsl_embedded_tests.blood` are generated by `tools/embed_dsl.blood` (`blood run modelhike.embedding.main` from the package directory) from the canonical specifications in `dsl/`; regenerate them after editing those specifications rather than editing the generated files directly. The generated test pins each schema's SHA-256 digest and byte length.

---

## `devtester/` — executable smoke harness

`devtester/dev_main.blood` defines the package executable entry `main`. Its important types are:

- `CoreDevTester` — namespace-like harness type with built-in fixture constructors;
- `CoreDevReport` — counts for containers, modules, entities, APIs, diagnostics, IR entities/flows, verifier states/edges, exhaustion, and violation ID.

Built-in helpers include:

- `CoreDevTester.registry_domain_text()`
- `CoreDevTester.registry_common_text()`
- `CoreDevTester.inline_registry_model()`
- `CoreDevTester.leave_workflow_text()`
- `CoreDevTester.run_smoke(input)`
- `CoreDevReport.format_human(report)`

Without `--input`, the executable uses the inline Registry Management model. With `--input path`, it reads that file and treats it as `input.modelhike`. The standard smoke flow parses, hydrates, processes annotations, validates, lowers the built-in leave workflow to IR, and runs bounded BFS verification.

---

## `tests/` — integration tests and fixtures

Unit tests remain co-located with the implementation files they exercise (`src/**/*_tests.blood`). Cross-subsystem integration tests and all checked-in fixture data live under `tests/`:

| Directory | Purpose |
|---|---|
| `tests/` | Integration tests such as `verifier_tests.blood`, `conformance_tests.blood`, `ref_emitter_tests.blood`, `monitor_tests.blood`, `behavioral_diff_tests.blood`, `docs_gen_tests.blood`, `regex_golden_tests.blood`, `devtester_tests.blood`, `model_file_fixture_tests.blood`, `refactor_regression_tests.blood`, and `refactor_property_tests.blood` |
| `tests/fixtures/react/` | Frontend application fixture with `app.modelhike`, `common.modelhike`, and `main.tconfig` |
| `tests/fixtures/verify/` | Verification fixtures: `inventory.modelhike`, `leave.modelhike`, and `order_payment.modelhike` |
| `tests/fixtures/regex_golden/` | Regex golden corpus (`corpus.txt`, `words.txt`) plus expected-behavior captures used by the regex golden-corpus regression tests |
| `tests/fixtures/refactor_corpus/` | Refactor-verification corpus pinning malformed recovery, Unicode/CRLF spans, precedence/duplicates/lowering, adversarial semantics, and a realistic mixed model; see `tests/fixtures/README.md` |

The verification fixtures are used by semantics tests to exercise flow lowering, integer domain bounds, rule evaluation, invariant checking, scenario generation, reference emission, conformance harness generation, behavioral diffing, and runtime monitoring. The generated public `VerifyFixtures` API remains in `src/embedding/verify_embedded.blood` because Blood treats every `*/tests/*` file as test-only and excludes it from library builds.

---

## Cross-layer invariants

1. **Determinism:** sorted paths, canonical JSON, fixed registration order, explicit profiles, and stable digests.
2. **Source traceability:** parsed objects retain `SourceSpan`; IR nodes retain `IrSource`; emitted reference code carries `SourceMapEntry`.
3. **No hidden host effects:** host capabilities appear only in `needs` declarations at the boundary functions listed above.
4. **No hidden mutation of the model:** passes consume or transform `ModelSpace` explicitly; rendering borrows it.
5. **Fail-closed trust boundaries:** strict publication evaluates evidence before destination writes and rehashes staged bytes before promotion.
6. **Single ownership of semantics:** the IR interpreter is the reference execution semantics; generated-target conformance compares against it instead of redefining behavior.
