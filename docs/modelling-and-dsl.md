# Modelling and DSL

The modelling layer turns `.modelhike` source text into an arena-indexed `ModelSpace`. It contains input loading, lexical/parser utilities, architecture and domain object definitions, API annotations, structured code logic, and parsers for the extended DSL object families.

The normative grammar is the set of specifications in [`../dsl/`](../dsl/modelHike.dsl.md). This guide explains how those specifications map onto Blood types.

---

## Input loading

### Core input types

| Type | Role |
|---|---|
| `ModelSourceFile` | `identifier` plus full source `content` |
| `LoadedInput` | `domain_files`, optional `common_model`, optional `generation_config` |
| `InlineModelLoader` | Pure in-memory loader used by tests, tools, hosts, and the playground |
| `InputResolver` | Host filesystem boundary for file/directory input |

`InlineModelLoader` construction is explicit and deterministic:

```blood
let input = InlineModelLoader.single("shop.modelhike", domain_text)
    .with_common("common.modelhike", common_text)
    .with_config("main.tconfig", "server.port=8080\n")
    .load()
```

`InputResolver.load_file_or_directory(path)` is the filesystem boundary. Directory input:

1. loads `common.modelhike` into `common_model` when present;
2. loads `main.tconfig` into `generation_config` when present;
3. loads every other file ending in `.modelhike`;
4. sorts domain files lexicographically by identifier.

Single-file input loads that file as the sole domain file and then looks for adjacent `common.modelhike` and `main.tconfig` in its parent directory.

`LoadedInput.config_file()` parses `generation_config` into `ConfigFile`, or returns an empty `ConfigFile` when no configuration file exists.

### Support files

- **`common.modelhike`** is model text shared across domain inputs, normally containing reusable common types such as `Reference`, `ExtendedReference`, `CodedValue`, and audit/mixin structures.
- **`main.tconfig`** is key/value generation configuration. During rendering, entries are seeded into `GenerationContext` as string variables.

### Parsing entry points

| API | Behavior |
|---|---|
| `ModelFileParser.parse(identifier, content)` | Parse one source into a fresh `ModelSpace` |
| `ModelFileParser.parse_into_space(ms, identifier, content)` | Merge one source into an existing model space |
| `ModelFileParser.parse_loaded(input)` | Parse common input and all domain files into one `ModelSpace` |

When a model uses built-in common types without defining them, `BuiltinCommonTypes.append_used` injects canonical definitions for `Reference`, `CodedValue`, or `ExtendedReference` into a synthetic `Commons` module. The helper `BuiltinCommonTypes.is_common_model_file` recognizes user and injected common sources.

---

## Parsing infrastructure

### `LineParser`

`LineParser` is a line-oriented cursor over one source file. It preserves raw lines, position, file identifier, and source spans. Important methods include:

- navigation: `line_count`, `is_eof`, `lines_remaining`, `position`, `skip_line`, `skip_lines`, `reset`;
- inspection: `current_raw`, `current_line`, `current_line_trim_trailing`, `lookahead_raw`, `lookahead_line`, `peek_line`, `lookahead_non_empty`, `remaining_text`;
- classification: `is_comment_line`, `is_current_line_empty_or_commented`, `has_only`;
- provenance: `current_span(level)`.

### `ParserUtil`

`ParserUtil` centralizes lexical and metadata handling. It provides normalization, first-word extraction, inline description extraction, tag/attribute/constraint parsing, valid-value parsing, comma splitting that respects nesting, `@` reference extraction, API route-prefix detection, brace-balance checks, and pending metadata collection.

Key functions include `normalize_for_variable_name`, `first_word`, `drop_first_word`, `extract_inline_description`, `joined_description`, `parse_valid_value_set`, `parse_attributes`, `parse_constraints`, `extract_at_references`, `parse_tags`, `parse_technical_implications`, `parse_name_metadata`, and `collect_pending_metadata`.

### `model_regex.blood`

The model regex catalog is implemented with `regex_builder` and exposed as `ModelRegex`. It composes shared lexical fragments from `CommonRegex` with higher-level ModelHike patterns for quoted-string and number captures, function names, valid values, tags, attributes, constraints, members, infrastructure headers, and custom list APIs. Because fragments are typed `Pat` values, parser regexes are composed without handwritten escaping or precedence errors.

---

## `ModelSpace`, registrations, and type spellings

### `ModelSpace`

`ModelSpace` owns the model arenas:

```text
systems, virtual_groups, infra_nodes, containers, modules,
entities, dtos, flows, rules, ui_views, printables, configs,
hierarchies, agents, apis
```

It also contains `parsed_types`, parsed `tconfig`, accumulated parse diagnostics, and the model `name`.

Every arena has an `add_*` method returning its typed ID. Typed views avoid deep copies:

```blood
if ms.entity_view(entity_id) is .Some(entity) {
    // borrowed entity view
}
```

### `ParsedTypesCache` and `TypeRegistration`

`ParsedTypesCache` records type registrations and normalized-name indices. A `TypeRegistration` contains:

| Field | Meaning |
|---|---|
| `name` | Display/registered spelling |
| `normalized_name` | Lowercase normalized lookup key |
| `artifact_kind` | Hydrated artifact classification |
| `arena_index` | Index in `entities` or `dtos` |
| `is_dto` | Which arena owns `arena_index` |

`ModelSpace.find_type(name)` resolves model type names and reference spellings. This is used by validation, template wrappers, sample-data generation, and semantic lowering.

### `ArtifactKind`

Hydration classifies entities and DTOs into exactly these variants:

| Variant | Meaning |
|---|---|
| `Entity` | Persistent/domain entity |
| `Cache` | Cache artifact, conventionally a name ending in `Cache` |
| `ApiInput` | API input artifact, conventionally a name ending in `Input` |
| `EmbeddedType` | Embedded/value object with no primary-key entity identity |
| `Service` | Method-bearing service artifact |
| `ValueType` | Value type artifact |
| `Dto` | Data-transfer object |
| `Workflow` | Workflow artifact |
| `Unclassified` | Not yet classified or no specific classification |

The exact classification logic is `HydrateModelsPass.classify_entity` and `classify_dto`.

### `TypeKind` and `TypeInfo`

`TypeKind` variants are:

```text
Unknown, Int, Decimal, Double, Float, Bool, String, Date, DateTime,
Buffer, Id, Any,
Reference(ReferenceTarget), MultiReference(Vec<ReferenceTarget>),
ExtendedReference(ReferenceTarget), MultiExtendedReference(Vec<ReferenceTarget>),
CodedValue(str), CustomType(str)
```

`TypeInfo` adds `is_array` and optional `given_name` to the kind. `TypeKind.parse` and `TypeInfo.parse` accept the DSL spellings.

Reference targets carry:

```text
target_name, given_name, field_name, field_type_name
```

Supported object-shaped spellings include:

| DSL spelling | Parsed shape |
|---|---|
| `Ref@Target` or `Reference@Target` | `Reference` target `Target` |
| `Ref@Target.field` | Reference target with field projection |
| `Reference@A,B` | `MultiReference` with targets `A` and `B` |
| `ExtendedReference@Target` | Extended reference target |
| `ExtendedReference@A,B` | `MultiExtendedReference` |
| `CodedValue` | Coded value type |
| custom model type name | `CustomType(name)` |

`TypeInfo.is_object()` identifies object-shaped reference/custom/coded-value kinds. `TypeInfo.object_string()` produces the canonical lookup spelling such as `Ref@Customer`, `Ref@Customer.city`, `Reference@A,B`, `ExtendedReference@Customer`, `CodedValue`, or the custom type name. `TypeInfo.type_name_for_debugging()` is a display spelling for diagnostics and template debugging.

---

## Architecture objects

### `C4System`

A system has `givenname`, normalized `name`, tags, attributes, technical implications, container references, infra nodes, virtual groups, body lines, description, and source span.

### `VirtualGroup`

Virtual groups nest containers and infrastructure nodes conceptually. Fields include `container_refs`, `infra_nodes`, raw `lines`, child `children`, tags, description, and source span.

### `InfraNode`

Infrastructure nodes carry an optional `node_type`, attributes, technical implications, tags, description, and typed `InfraProperty` key/value entries.

### `C4Container`

A container contains module member declarations (`module_members`), methods, annotations and invalid annotation lines, tags, attributes, technical implications, optional description, and source span.

Container helpers include `blueprint_tag` and `is_composite`. `#blueprint(name)` selects generation; composite/microservice containers bind templates through `@composite-container` instead of `@container`.

### `CompositeContainer`

`CompositeContainer` is a grouping wrapper containing multiple `C4Container` values.

### `C4Component` — module/submodule

A component/module has:

- `level` for nesting;
- IDs for owned `entities`, `dtos`, `flows`, `rules`, `printables`, `configs`, `ui_views`, `agents`, and nested `submodule_ids`;
- module-level `methods`, `expressions`, `named_constraints`, `apis`;
- annotations, attached sections, invalid lines, metadata, description, and span.

Modules are the unit used by container membership and scoped dependency traversal.

---

## Domain objects

### `DomainObject` and `DtoObject`

`DomainObject` represents entity-like artifacts and stores `artifact_kind`, mixins, properties, methods, named constraints, metadata, annotations, attached sections, APIs, description, and span.

`DtoObject` represents DTO-like artifacts. In addition to methods and APIs it has `derived_properties` and mixin support.

### `Property`

`Property` is the full parsed property representation:

| Group | Fields |
|---|---|
| Identity | `givenname`, normalized `name`, `raw_line`, `span` |
| Type | `type_info`, `array_multiplicity` |
| Presence | `required`, `is_unique`, `is_object_id`, `is_searchable` |
| Defaults/values | `default_value`, `valid_value_set` |
| Constraints | inline `constraints`, `applied_constraints`, `applied_default_expression` |
| Metadata | attributes, technical implications, tags, description |

`PropertyRequired` variants are `Optional`, `Mandatory`, `PrimaryKey`, `Conditional`, and `PrivateInternal`.

`Multiplicity` variants are `NoBounds`, `LowerBound(u64)`, and `Bounded(u64, u64)`.

`DerivedProperty` stores the declaration and metadata for DTO-derived values.

### Methods and parameters

`MethodObject` contains normalized identity, `params`, `return_type`, metadata, optional structured `logic`, raw declaration, and span.

Methods use either tilde-prefix or setext style:

- **Setext style** — signature line followed by a dash-only underline (`-----`). Logic starts immediately after the underline and is terminated by the exact `---` closing fence (which is consumed). Longer dash lines such as `----` inside the body are parsed as logic content, not closing fences. The body also terminates before the next DSL-prefix line (`*`, `_`, `@`, `#`, `~`, `+`, `=`, or a `-` field line) or the next top-level model member, leaving that line unconsumed — so an omitted `---` fence cannot swallow following properties or members.
- **Tilde style** — `~`-prefixed signature line with no underline. An optional logic block uses ` ``` `, `'''`, or `"""` (three or more identical fence characters); the closing fence must exactly match the opening fence.

Both styles attach parsed statements to `MethodObject.logic`; see [codelogic.dsl.md](../dsl/codelogic.dsl.md) for the complete grammar.

`MethodParam` combines `name`, `type_info`, and `ParameterMetadata`. Parameter metadata records presence, input/output direction, default value, description, constraints, attributes, valid values, and tags.

### Constraints and annotations

`ConstraintExpr` and `NamedConstraint` represent reusable constraints and named expressions. Properties can reference them through `@Name` spellings; validation reports unresolved references.

`Annotation` is a parsed `@ name:: value` line with normalized values and source provenance. `AttachedSection` represents attached named sections, retaining APIs, annotations, raw lines, invalid API/hierarchy/annotation lines, metadata, description, and span.

---

## APIs

### `ApiType`

The exact API variants are:

```text
Create, List, GetById, Update, Delete,
CustomList, CustomGet, CustomLogic,
PushData, PushDataList, Unknown
```

Standard annotations generate CRUD-style APIs. `@ apis:: none` suppresses default API generation for the object. Custom list/get APIs can reference object properties and query mappings; custom logic APIs carry an optional `MethodObject`; push APIs model inbound data pushes.

### `Api`

`Api` stores:

- `api_type`, generated/current `name`, original `givenname`;
- optional `route_prefix`, `path`, `base_url`, numeric `version`;
- `query_params` as `ApiQueryParam { key, mapping }`;
- involved `properties` and `condition_and`;
- optional custom-logic `method`;
- annotations, attributes, and source span.

Validation checks custom list/get property references and invalid API annotation forms. Wrappers expose API metadata and boolean kind predicates to templates.

---

## `CodeLogic`

`CodeLogic` is the structured representation of method-body logic. It parses pipe/depth-oriented text into a tree of `CodeLogicStmt` values. `CodeLogicStmtKind.parse` recognizes the exact statement keyword inventory; `CodeLogic.parse_lines` and `CodeLogic.parse_text` build logic trees.

Capability queries:

| Query | Meaning |
|---|---|
| `contains_data_access` | Data-access operations are present |
| `contains_transaction_control` | Transaction/savepoint/commit/rollback control is present |
| `contains_database` | Any database/data-access behavior is present |
| `contains_http_client` | HTTP client behavior is present |
| `contains_grpc_client` | gRPC client behavior is present |
| `contains_websocket` | WebSocket behavior is present |

`is_data_access`, `is_transaction_control`, `is_http_client`, `is_grpc_client`, and `is_block` classify individual statement kinds.

The statement-kind inventory is intentionally broad and exact. It includes control flow (`If`, `ElseIf`, `Else`, `For`, `While`, `Try`, `Catch`, `Finally`, `Throw`, `Switch`, `Case`, `Default`, compiler conditionals), ordinary logic (`Call`, `Assign`, `Return`, `Expr`, `Raw`, `Let`, `Match`, `When`, `EndMatch`), collection pipelines (`Pipe`, `Filter`, `Select`, `Map`, `Reduce`), database/query operations (`Db`, `Where`, `Include`, `OrderBy`, `Skip`, `Take`, `ToList`, `First`, `Single`, `DbInsert`, `DbUpdate`, `DbDelete`, `Set`, `GroupBy`, `Aggregate`, `DbProcCall`, `Params`, `Sql`, `DbRaw`, `DbEnv`), transactions (`Transaction`, `Savepoint`, `Commit`, `Rollback`), network operations (`Http`, `WebSocket`, `Path`, `Query`, `Headers`, `Auth`, `Expect`, `Body`, `HttpGraphQL`, `Variables`, `Grpc`, `Payload`, `Metadata`, `HttpRaw`), notification/publication operations (`Note`, `Notify`, `To`, `Subject`, `Title`, `Message`, `Priority`, `Severity`, `Channel`, `Data`, `Template`, `Publish`), plus `Break`, `Continue`, `NeedsReview`, and `Unknown`.

Block/leaf behavior is strict: `CodeLogicStmtKind.is_block` identifies block openers, while `CodeLogicSyntax.owned_continuations`, `CodeLogicSyntax.is_sub_statement_only`, `CodeLogicSyntax.is_branch_child`, and `CodeLogicSyntax.supports_result_let` define continuation ownership. A same-depth continuation is owned only when no blank/pipe-only separator intervenes; violations produce `E618` diagnostics during validation.

The normative grammar is [codelogic.dsl.md](../dsl/codelogic.dsl.md).

---

## Extended DSL objects

`extended_common.blood` defines shared line structures (`DslDirective`, `DslBodyLine`) and `ExtendedDsl.is_known_top_level_start`. The seven extended object parsers are pure line parsers: each has `can_parse(parser)` and `parse(parser)` where applicable.

### `FlowObject`

Parser: `FlowParser`. Specification: [flow.dsl.md](../dsl/flow.dsl.md).

A flow stores directives, states, transitions, participants, messages, waits, calls, steps, parallel regions, branches, return lines, raw lines, metadata, and source span.

Important syntax families include:

```text
state DRAFT
[*] --> DRAFT
\__ DRAFT -> SUBMITTED : submit [employee]
```

Flows support state-machine lifecycles, participant/message interactions, waits, calls, named steps, branches, parallel regions, and terminal-state modelling. `FlowState`, `FlowTransition`, `FlowParticipant`, `FlowMessage`, `FlowWait`, `FlowCall`, `FlowStep`, `FlowParallelRegion`, and `FlowBranch` are the typed line-level nodes. Flow transitions retain event, guard expression, roles, and actions; these become semantic transitions during lowering.

### `RulesObject`

Parser: `RulesParser`. Specification: [rules.dsl.md](../dsl/rules.dsl.md).

Rules objects can contain conditional rules, decision tables, decision-tree nodes, score rules, classification rules, matching rules, formulas, constraint rules, composition calls, input/output parameters, hit-policy text, and source provenance.

Typed nodes include `RuleParam`, `ConditionalRule`, `DecisionTable`, `DecisionTreeNode`, `ScoreRule`, `ClassificationRule`, `MatchingRule`, `FormulaRule`, `ConstraintRule`, and `RuleCompositionCall`. During lowering, supported conditional/reject/table logic becomes `IrRule`; unsupported or opaque constructs are recorded in coverage.

### `ConfigObject`

Parser: `ConfigObjectParser`. Specification: [config.dsl.md](../dsl/config.dsl.md).

Configuration objects model typed or grouped configuration. The object stores `config-kind` information, groups, properties, description, and metadata. Templates access them through `ConfigRef` members such as `groups` and `properties`.

### `PrintableObject`

Parser: `PrintableParser`. Specification: [printable.dsl.md](../dsl/printable.dsl.md).

Printables describe report/document output. The object stores bound objects, conditionals, header/footer rows, locale, output formats, page settings, page breaks, and sections. Template members expose `bound-objects`, `header-rows`, `footer-rows`, `output-formats`, `page`, `page-breaks`, and `sections`.

### `UiView`

Parser: `UiViewParser`. Specification: [uiview.dsl.md](../dsl/uiview.dsl.md).

UI views model screens and interaction structure. They retain title, sections, bindings, actions, description, and metadata. Template wrappers expose `title`, `sections`, `bindings`, `actions`, and `has-*` predicates.

### `HierarchyObject`

Parser: `HierarchyParser`. Specification: [hierarchy.dsl.md](../dsl/hierarchy.dsl.md).

Hierarchies attach operation trees to an owner object/section. `HierarchyObject` stores `owner`, `section`, operations, and metadata. Invalid hierarchy lines are preserved as invalid attached-section lines and diagnosed with `E614`.

### `AgentObject`

Parser: `AgentParser`. Specification: [agent.dsl.md](../dsl/agent.dsl.md).

Agent objects model prompts, tools, slash commands, guardrails, sections, and component kind. Templates expose `kind`, `prompts`, `tools`, `slash-commands`, `guardrails`, and `sections`.

---

## Extended DSL specification index

| Object | Specification |
|---|---|
| Core architecture/domain model | [modelHike.dsl.md](../dsl/modelHike.dsl.md) |
| Flows | [flow.dsl.md](../dsl/flow.dsl.md) |
| Rules | [rules.dsl.md](../dsl/rules.dsl.md) |
| Config objects | [config.dsl.md](../dsl/config.dsl.md) |
| Printables | [printable.dsl.md](../dsl/printable.dsl.md) |
| UI views | [uiview.dsl.md](../dsl/uiview.dsl.md) |
| Agents | [agent.dsl.md](../dsl/agent.dsl.md) |
| Hierarchies | [hierarchy.dsl.md](../dsl/hierarchy.dsl.md) |
| Attached sections | [attached-sections.dsl.md](../dsl/attached-sections.dsl.md) |
| Code logic | [codelogic.dsl.md](../dsl/codelogic.dsl.md) |
| TemplateSoup and SoupyScript | [templatesoup.dsl.md](../dsl/templatesoup.dsl.md) |

---

## Minimal end-to-end modelling example

```text
===
Shop API
====
+ Ordering

=== Ordering ===

Order
=====
** id: ID
* status: String
- customer: Ref@Customer

Customer
========
** id: ID
* name: String

Order Flow
>>>>>>>>>>
state DRAFT
state SUBMITTED
[*] --> DRAFT
\__ DRAFT -> SUBMITTED : submit [customer]
```

This source declares one container (`Shop API`), one module (`Ordering`), two domain types, one reference relationship, and one lifecycle flow. Parsing creates arena entries and typed relationships; hydration resolves module membership, artifact kinds, mixins, reference normalization, API annotations, and defaults; validation adds structured diagnostics with source spans when references or grammar are invalid.
