# Scripting and Templates

The scripting layer executes two closely related blueprint languages:

- **SoupyScript** (`.ss`): imperative orchestration statements such as loops, conditionals, file copying/rendering, function definitions, shell-command recording, and render control.
- **TemplateSoup** (`.teso`): text templates with inline `{{ expression }}` interpolation plus the same statement/control vocabulary where needed.

Both execute against the same pure `GenerationContext`, use the same expression evaluator, modifiers, wrappers, and blueprint asset resolution rules, and record output artifacts in memory.

Normative syntax lives in [templatesoup.dsl.md](../dsl/templatesoup.dsl.md), which specifies both TemplateSoup `.teso` templates and SoupyScript `.ss` statements.

---

## Execution entry points

| API | Purpose |
|---|---|
| `TemplateEngine.execute_script(source, ms, ctx)` | Execute SoupyScript source |
| `TemplateEngine.render(source, ms, ctx)` | Render TemplateSoup source and return text |
| `TemplateEngine.render_checked(source, ms, ctx)` | Render, returning `.None` when the render was stopped/discarded |
| `TemplateEngine.render_inline_expressions(line, ms, ctx)` | Expand inline `{{ ... }}` expressions in one line |
| `TemplateEngine.execute_lines(lines, start, end, ms, ctx, template_mode)` | Shared line executor used by both modes |

Typical hosts do not call these directly for every blueprint file; `BlueprintAssetBundle.execute` and `InlineBlueprintSnapshot.execute` locate `main.ss`, process front matter, and orchestrate the bundle.

```blood
let ctx = GenerationContext.new()
ctx.set_str("project", "HelpDesk")
let text = TemplateEngine.render("Hello {{ project | uppercase }}\n", ms, mut ctx)
```

---

## Front matter

`.ss` and `.teso` files may start with a dashed fence, simple `key : value` lines, slash directives, and a closing dashed fence. `FrontMatter.parse(source)` returns `FrontMatter` with:

| Field | Meaning |
|---|---|
| `values` | Ordered key/value variables |
| `include_if` | Parsed `/include-if` condition |
| `include_for` | Parsed `/include-for` directive |
| `file_name` | Parsed `/file-name` directive |
| `unrecognised` | Unrecognized slash directives |
| `body_start_line` | First line after the closing fence |

`FrontMatter.process(source, ms, ctx)` loads variables into memory, validates symbol requests, evaluates `/include-if`, reports unrecognized parsing directives, and returns `(FrontMatter, included)`.

Recognized `symbols-to-load` values are exactly:

| Symbol | Effect |
|---|---|
| `typescript` | Load TypeScript type/default-value naming symbols |
| `mongodb_typescript` | Load MongoDB-flavored TypeScript symbols |
| `java` | Load Java type/default-value naming symbols |
| `noMocking` | Disable mock-oriented symbol behavior where blueprints consult it |

Unknown symbol names are hard render errors with deterministic available-option suggestions.

---

## Statements

`StatementKind` has 18 executable statement variants plus parser sentinels `Content`, `Empty`, and `Unknown`. `TemplateStatements.kind_for_line` in `stmts.blood` maps source lines to kinds. The statement line patterns live in the `TemplateRegex` catalog, while `RegexUtil` supplies the shared whole/prefix matching helpers.

| Source statement | `StatementKind` variant | Role |
|---|---|---|
| `for` | `For` | Iterate arrays/model collections; exposes loop metadata |
| `if` (`else-if`/`else` handled as branches) | `If` | Conditional rendering/execution |
| `func` | `Function` | Define a template/script function |
| `call` | `Call` | Invoke a function |
| `copy-file` | `CopyFile` | Copy a static blueprint asset into output |
| `render-file` | `RenderFile` | Render a `.teso` file into output |
| `import-file` | `ImportFile` | Execute/import another blueprint file |
| `fill-and-copy-file` | `FillAndCopyFile` | Copy with inline expression filling |
| `copy-folder` | `CopyFolder` | Copy a folder tree |
| `render-folder` | `RenderFolder` | Render all matching templates in a folder tree |
| `run-shell-cmd` | `RunShellCmd` | Record a shell command for explicit host execution |
| `console-log` | `ConsoleLog` | Append a log message |
| `announce` | `Announce` | Emit an announcement/log message |
| `set` | `SetVar` | Assign an evaluated value |
| `set-str` | `SetStr` | Assign a string value |
| `fatal-error` | `ThrowError` | Record a hard error and abort rendering |
| `stop-render` | `Stop` | Stop the current render/file according to context semantics |
| `spaceless` | `Spaceless` | Toggle whitespace-collapsing mode |

Hard errors such as unrecognized statements and missing imports set `GenerationContext.aborted`; enclosing script/template loops stop and remaining output is suppressed. `fatal-error` and `stop-render` control the current render without performing host I/O.

---

## Working memory and generation context

### `WorkingMemory`

`WorkingMemory` is an ordered-map variable store with snapshot frames. Important operations:

- `has`, `get`, `set`, `set_local`, `remove`;
- `push_snapshot`, `pop_snapshot`;
- `keys`, `snapshot_keys`;
- path operations `set_path`, `get_path`, `remove_path`.

Snapshots provide lexical isolation for loop/function scopes. `set` writes through the visible scope chain where appropriate; `set_local` writes only the current frame.

### `GenerationContext`

`GenerationContext` is the complete execution state:

| Field group | Fields |
|---|---|
| Variables/functions | `memory`, `functions`, `loaded_symbols`, `object_values` |
| Blueprint state | `active_blueprint`, `blueprint_assets` |
| Output state | `output_folder_stack`, `artifacts` |
| Diagnostics/logging | `diagnostics`, `warnings`, `logs` |
| Control | `spaceless`, `stop`, `stop_file`, `aborted` |
| Host policy | `dry_run`, `shell_enabled`, `shell_commands` |

Important methods include `push_snapshot`, `pop_snapshot`, `set`, `set_local`, `get`, `has`, `set_str`, output-folder push/pop, `record_artifact`, `add_text_artifact`, `register_function`, and `load_symbols`.

Artifacts are `GeneratedArtifact { path, content, mode, template_name, object_name }`. Paths are normalized by `GeneratedArtifact.normalize_path_for_blueprint_output`: blueprint-root `/` means generation root, not host filesystem root.

Blueprint rendering seeds these context variables before `main.ss` executes:

| Variable | Value |
|---|---|
| `@container` / `@composite-container` | The target container reference |
| `@mock` | Mock-data provider used by `sample-*` modifiers |
| `working_dir` | Current output folder (default `/`) |
| `model_json` | Canonical semantic fingerprint JSON (entities, fields, invariants, flows, rules) for executable model data |
| `model_document_json` | Lossless full `ModelSpace` document (all parsed constructs, CodeLogic ASTs, workflows, DTOs, UIViews, printables, configs, hierarchies, agents, attached sections, APIs, source spans) |
| `main.tconfig` entries | Configuration defaults such as `Product-name` |

---

## Expressions and operators

Expressions are tokenized and evaluated by `expr.blood`. Public entry points include `TemplateExpressions.evaluate`, `TemplateExpressions.evaluate_condition`, `TemplateExpressions.evaluate_with_modifiers`, `TemplateExpressions.split_modifiers`, and `TemplateValue.apply_modifier_chain`.

Values are typed as `TemplateValue`. Truthiness is explicit: null/false/zero/empty string/empty list are false; maps and model references are true.

### Operator inventory

`OperatorKind` has exactly 19 variants:

| Operator | Kind | Notes |
|---|---|---|
| `or` | `Or` | lowest-precedence boolean infix; `||` is an accepted alias |
| `and` | `And` | boolean infix; `&&` is an accepted alias |
| `==` | `Eq` | equality for compatible scalar/list/map values or nil |
| `!=` | `NotEq` | inequality |
| `<` | `Lt` | numeric/string ordering as implemented by expression evaluation |
| `<=` | `Le` | ordering |
| `>` | `Gt` | ordering |
| `>=` | `Ge` | ordering |
| `in` | `In` | membership |
| `not-in` | `NotIn` | negative membership |
| `contains` | `Contains` | string contains string |
| `starts-with` | `StartsWith` | string prefix test |
| `ends-with` | `EndsWith` | string suffix test |
| `matches` | `Matches` | string pattern match |
| `+` | `Add` | numeric addition |
| `-` | `Sub` | numeric subtraction |
| `*` | `Mul` | numeric multiplication |
| `/` | `Div` | numeric division |
| `not` | `Not` | prefix negation; `!` is an accepted alias |

Arithmetic binds tighter than comparison/membership, which binds tighter than equality, then `and`, then `or`. Unknown infix words are diagnosed with deterministic operator suggestions. Strict type misuse produces diagnostics rather than silent coercion.

### Modifier chains

A pipe chain applies modifiers left-to-right:

```text
{{ entity.name | snakecase | uppercase }}
{{ values | join(", ") }}
{{ property.type-info | typename }}
```

`+` is the modifier-chain separator in source syntax as described by the TemplateSoup specification; `TemplateExpressions.split_modifiers` and `TemplateModifiers.split_chain` preserve nested argument boundaries rather than splitting naively. Individual application is receiver-oriented as `value.apply_modifier(...)` or `value.apply_modifier_checked(...)`, while chains use `value.apply_modifier_chain(...)`.

---

## Built-in modifiers

`ModifierKind` has 44 built-in modifiers plus `BlueprintCustom` and the `Unknown` sentinel. Names are matched case-insensitively after trimming, so documented lower-case spellings and their camel-case written forms normalize to the same kind.

### String and case

| Modifier | Input | Result |
|---|---|---|
| `lowercase` | string | lowercase string |
| `uppercase` | string | uppercase string |
| `lowerfirst` | string | first character lowercased |
| `upperfirst` | string | first character uppercased |
| `capitalise` | string | words capitalised |
| `trim` | string | leading/trailing whitespace removed |
| `replace(from, to)` | string | all occurrences replaced; exactly two arguments required |
| `nl2br` | string | newline sequences converted to `<br/>` |
| `length` | string | Unicode grapheme count as a float |
| `urlencode` | string | URL-encoded string |
| `urldecode` | string | URL-decoded string |
| `kebabcase` | string | folder/name-normalized kebab case |
| `split-camel-to-kebabcase` | string | camel boundaries split into kebab case |
| `snakecase` | string | camel/name input converted to snake case |
| `identifier-case` | string | normalized programming identifier spelling |
| `package-case` | string | normalized package/module spelling |
| `plural` | string | deterministic pluralized word |

### Collection and math

| Modifier | Input | Result |
|---|---|---|
| `abs` | number | absolute value as float |
| `min` | numeric list | minimum as float, null for empty input |
| `max` | numeric list | maximum as float, null for empty input |
| `sort` | list | sorted list |
| `reverse` | list | reversed list |
| `first` | list | first element or null |
| `last` | list | last element or null |
| `join` / `join(separator)` | list | display strings joined with optional separator |
| `sum` | numeric list | sum as float |
| `avg` | numeric list | average as float, null for empty input |
| `count` | list or map | element/entry count as float |
| `sqrt` | number | square root as float |
| `round` | number | rounded value as float |

### Date and format

| Modifier | Input | Result |
|---|---|---|
| `date` | integer list `[year, month, day, hour, minute, second]` | UTC ISO-style date-time string; missing components default deterministically |
| `format(pattern)` | date/time string | date/time formatted according to the supplied pattern |

### Object maps

| Modifier | Input | Result |
|---|---|---|
| `keys` | map | sorted key list |
| `values` | map | values in deterministic order; homogeneous strings/numbers are sorted |

### Language and type mapping

| Modifier | Input | Result |
|---|---|---|
| `typename` | typed model value/`TypeValue` | TypeScript type name by default, Java type name when `java` symbols are loaded |
| `default-value` | typed model value/`TypeValue` | TypeScript default value by default, Java default when `java` symbols are loaded |
| `graphql-typename` | typed model value/`TypeValue` | GraphQL type name |

`lang_libs.blood` implements the exact mappings through `TypeScriptTypes.typename`, `TypeScriptTypes.default_value`, `JavaTypes.typename`, `JavaTypes.default_value`, and `GraphqlTypes.typename`. It also exposes text helpers such as `TemplateText.camel_to_kebab`, `TemplateText.camel_to_snake`, `TemplateText.normalize_for_folder_name`, and `TemplateText.normalize_for_package_name`.

### Mock data, model lookup, and APIs

| Modifier | Input | Result |
|---|---|---|
| `filter-string` | map | query/filter string representation for API generation |
| `sample-json` | entity or DTO reference | deterministic sample JSON/object text |
| `sample-value` | typed model value/property | deterministic scalar or object sample value |
| `sample-query` | API reference | deterministic sample query string/path parameters |
| `get-object` | type name string | entity/DTO wrapper for a model type, with diagnostics when unresolved |
| `get-last-recursive-prop(objectType)` | property path | recursive terminal property wrapper, with property/type suggestions on failure |
| `apis` | entity/DTO reference or type name | list of API wrappers for the object |

Sample object behavior is intentionally exact: custom object types recurse with depth and self-recursion protection; reference, extended-reference, multi-reference, and coded-value kinds use fixed literal shapes; unresolved or unknown object types use the bare `--UnKnown--` marker. Array samples use deterministic bracket spacing, while object property commas follow declaration order.

### Custom blueprint modifiers

A blueprint can define `_modifiers_/<name>.teso`. Unknown modifier resolution checks that asset before failing. Custom modifier front matter can declare:

- `params` — when present and nonempty, calls require parenthesized arguments;
- `type` — optional compatible input type (`string`, `double`, `bool`/`boolean`, `array`, `object`, or `any`);
- `input` — rename the injected input variable from its default `value`.

Argument-shape and input-type misuse produce deterministic diagnostics. Unknown modifiers produce a `'<name>' not found` message with available built-in and custom modifier suggestions.

---

## `TemplateValue` and wrapper model access

`TemplateValue` is the closed value representation used by expressions. Scalar/data variants are `Null`, `Bool`, `Int`, `Float`, `Str`, `List`, and `Map`. Model references are lightweight typed-ID values: `SystemRef`, `ContainerRef`, `ModuleRef`, `EntityRef`, `DtoRef`, property/method/param/API references, `FlowRef`, `RulesRef`, `UiViewRef`, `PrintableRef`, `ConfigRef`, `HierarchyRef`, `AgentRef`, `FlatLogicLine`, `TypeValue`, `Loop`, and `MockData`.

`TemplateValue.known_members()` in `wrappers.blood` defines static members; `member_candidates` adds dynamic attributes and `has-prop-<name>` candidates for entities/DTOs; `resolve_member` performs lookup.

### Container members

`name`, `given-name`, `givenname`, `description`, `has-description`, `modules`, `commons`, `default-module`, `types`, `has-any-apis`.

### Module members

`agent-prompts`, `agent-tools`, `agents`, `apis`, `configs`, `description`, `dtos`, `embedded-types`, `entities`, `entities-and-dtos`, `expressions`, `flows`, `functions`, `given-name`, `givenname`, `guardrails`, `has-agents`, `has-any-apis`, `has-configs`, `has-description`, `has-dtos`, `has-embedded-types`, `has-entities`, `has-expressions`, `has-flows`, `has-functions`, `has-mutation-apis`, `has-named-constraints`, `has-printables`, `has-push-apis`, `has-query-apis`, `has-rules`, `has-services`, `has-ui-views`, `methods`, `mutation-apis`, `name`, `named-constraints`, `printables`, `push-apis`, `query-apis`, `rules`, `services`, `slash-commands`, `types`, `ui-views`.

### Entity members

`apis`, `cache`, `common`, `description`, `dto`, `entity`, `folder-name`, `folder_name`, `given-name`, `givenname`, `has-any-apis`, `has-db-logic`, `has-db-txn-logic`, `has-description`, `has-grpc-logic`, `has-hierarchy`, `has-http-logic`, `has-methods`, `has-push-apis`, `has-ws-logic`, `hierarchies`, `hierarchy`, `methods`, `name`, `properties`, `push-data-apis`, `service`, `workflow`.

### DTO members

`name`, `given-name`, `givenname`, `description`, `has-description`, `properties`, `entity`, `service`, `dto`, `common`, `cache`, `workflow`, `apis`, `has-any-apis`, `has-push-apis`, `push-data-apis`, `hierarchies`, `hierarchy`, `has-hierarchy`, `methods`, `has-methods`, `has-db-logic`, `has-db-txn-logic`, `has-http-logic`, `has-ws-logic`, `has-grpc-logic`.

### Property members

Entity, DTO, and module property wrappers share:

`applied-constraints`, `applied-default-expression`, `constraints`, `custom-type`, `default-value`, `description`, `given-name`, `givenname`, `has-applied-constraints`, `has-applied-default-expression`, `has-constraints`, `has-default-value`, `has-description`, `has-valid-value-set`, `is-any`, `is-array`, `is-bool`, `is-boolean`, `is-buffer`, `is-coded-value`, `is-custom-type`, `is-date`, `is-extended-reference`, `is-id`, `is-number`, `is-object`, `is-primary-key`, `is-reference`, `is-required`, `is-searchable`, `is-string`, `is-unique`, `is-yesno`, `name`, `obj-type`, `reference-field`, `reference-field-type`, `reference-target`, `type`, `type-info`, `type-name`, `valid-value-set`.

`is-object` delegates to `TypeInfo.is_object`; `obj-type` delegates to `TypeInfo.object_string`.

### Method members

Entity, DTO, and module method wrappers share:

`description`, `given-name`, `givenname`, `has-db-logic`, `has-db-txn-logic`, `has-description`, `has-grpc-logic`, `has-http-logic`, `has-logic`, `has-parameters`, `has-return-type`, `has-ws-logic`, `logic-lines`, `name`, `parameters`, `return-type`.

### Parameter members

`default-value`, `description`, `has-default-value`, `has-description`, `is-array`, `is-inout`, `is-output`, `is-required`, `name`, `type`, `type-name`.

### API members

Entity, DTO, and module API wrappers share:

`base-url`, `custom-params`, `entity`, `given-name`, `givenname`, `has-path`, `input-type`, `is-and-condition-for-properties-involved`, `name`, `path`, `properties-involved`, `query-params`, `return-type`, `route-prefix`, `type`, `version`, `is-create`, `is-delete`, `is-get-by-custom-logic`, `is-get-by-custom-props`, `is-get-by-id`, `is-list`, `is-list-by-custom-logic`, `is-list-by-custom-props`, `is-mutation-by-custom-logic`, `is-push-data`, `is-push-datalist`, `is-update`.

### Flow members

`description`, `flow-mode`, `given-name`, `givenname`, `has-description`, `kind`, `mode`, `name`, `branches`, `calls`, `messages`, `participants`, `returns`, `states`, `steps`, `transitions`, `waits`.

### Rules members

`classifications`, `composition-calls`, `conditional-rules`, `constraint-rules`, `decision-table`, `description`, `formulas`, `given-name`, `givenname`, `has-description`, `hit-policy`, `inputs`, `matching-rule`, `name`, `outputs`, `rule-type`, `score-rules`, `source`, `tree-nodes`.

### UI view members

`actions`, `bindings`, `description`, `given-name`, `givenname`, `has-actions`, `has-bindings`, `has-description`, `has-sections`, `name`, `sections`, `title`.

### Agent members

`description`, `given-name`, `givenname`, `guardrails`, `has-description`, `has-prompts`, `has-tools`, `kind`, `name`, `prompts`, `sections`, `slash-commands`, `tools`.

### Config members

`config-kind`, `description`, `given-name`, `givenname`, `groups`, `has-description`, `name`, `properties`.

### Hierarchy members

`given-name`, `givenname`, `has-operations`, `name`, `operations`, `owner`, `section`.

### Printable members

`bound-objects`, `conditionals`, `description`, `footer-rows`, `given-name`, `givenname`, `has-description`, `header-rows`, `locale`, `name`, `output-formats`, `page`, `page-breaks`, `sections`.

### Flattened code-logic members

`assign-lhs`, `assign-rhs`, `call-expression`, `case-value`, `catch-type`, `catch-variable`, `chain-indent`, `closing-kind`, `condition`, `depth`, `expression`, `for-collection`, `for-item`, `indent`, `is-close`, `is-leaf`, `is-open`, `kind`, `lambda-body`, `lambda-param`, `let-name`, `merged-db-raw-result-let`, `merged-db-raw-result-let-name`, `parent-indent`, `parent-kind`, `reduce-accumulator`, `reduce-expression`, `reduce-initial`, `reduce-item`, `return-expression`, `switch-subject`, `throw-expression`.

`CodeLogic.flatten_template_lines(logic)` converts a structured `CodeLogic` tree into deterministic `FlatLogicLine` wrappers for templates.

### Loop, mock, type, list, and map members

| Value | Members |
|---|---|
| `Loop` | `first`, `last` |
| `MockData` | `object-id` |
| `TypeValue` | `kind`, `type-name`, `name`, `is-array` |
| `List` | `count`, `length`, `first`, `last` |
| `Map` | dynamic keys stored in the ordered map |

### Dynamic attributes and `has-prop-<name>`

Entity and DTO wrappers also expose authored attributes through their original and normalized keys. For every property `foo`, the wrapper exposes dynamic boolean `has-prop-foo`. Resolution is case/identifier tolerant through the wrapper normalization helper. Dynamic values explicitly stored in `GenerationContext.object_values` under an object identity take precedence before static wrapper resolution.

---

## Blueprint loading and aggregation

### Sources

`BlueprintSource` is closed over:

```text
Embedded(BlueprintAssetBundle), LocalDir(str), Inline(InlineBlueprintSnapshot)
```

A bundle is a named vector of `EmbeddedAsset` values. Loading local directories is the only filesystem boundary in this subsystem.

### Inline snapshots

`InlineBlueprintSnapshot` stores:

```text
name: str
files: OrderedMap<str, OrderedMap<str, str>>  // folder -> filename -> content
```

Construction and conversion APIs:

- `InlineBlueprintSnapshot.new(name)`
- `add_file(folder, filename, content)`
- `from_json(json)`
- `to_asset_bundle()`
- `InlineBlueprint.parse(json)`

`from_json` uses strict RFC 8259 JSON parsing. It accepts the canonical shape:

```json
{"name":"example","files":{"":{"main.ss":"console-log \"hi\""}}}
```

It also accepts the shorthand `scripts` / `templates` / `folders` / `modifiers` wire shape. Trailing bytes, non-string file contents, nested noncanonical folder objects, and malformed JSON are rejected.

### Local and embedded aggregation

| API | Behavior |
|---|---|
| `BlueprintAssetBundle.load_local_dir(path, name)` | Recursively load one local blueprint directory, preserving binary content and host permission bits |
| `BlueprintAggregator.new()` | Empty aggregator |
| `add_local_root(root)` | Register a directory containing one subdirectory per blueprint and discover names once |
| `add_embedded(bundle)` | Register an embedded bundle |
| `names()` | Sorted union of embedded and local blueprint names |
| `embedded_bundle(name)` | Lookup only embedded bundles |
| `bundle_named(name)` | Local directories overlay embedded blueprints by name |

Local lookup expects `<root>/<blueprint-name>/main.ss`. Non-directory roots and non-directory blueprint entries are ignored, path-like blueprint names are rejected so lookups cannot escape the overlay root, and discovery happens at registration time so pure queries remain data-only. Loading sorts entries deterministically, skips `.DS_Store`, and preserves binary files and POSIX mode bits (with a `0644` fallback on virtual filesystems).

### Execution

`bundle.execute(ms, ctx)` prepares the context, locates `main.ss`, processes front matter, and executes the bundle. `snapshot.execute(ms, ctx)` converts an inline snapshot to a bundle and follows the same path.

`GenerationContext.prepare_for_blueprint` records the active blueprint and indexes blueprint-relative paths exactly, allowing deterministic resolution of `_root_`, `_modifiers_`, `_functions_`, and extensionless basenames. A missing `main.ss` is surfaced as `E101` by the render pass.

---

## Authoring guidance

1. Prefer `render-file`/`copy-file` orchestration in `main.ss` and keep `.teso` templates focused on output text.
2. Use exact model wrapper members rather than stringly typed name reconstruction.
3. Use `has-*` predicates before optional collections or descriptions.
4. Use `sample-json`, `sample-value`, and `sample-query` for deterministic examples instead of handwritten mocks.
5. Keep shell commands out of portable blueprints; if unavoidable, record them with `run-shell-cmd` and document that hosts must opt in.
6. Put reusable transformations in `_modifiers_/` with explicit `params` and `type` front matter.
7. Use `/include-if` for conditional inclusion and `symbols-to-load` only for the four documented symbol sets.
