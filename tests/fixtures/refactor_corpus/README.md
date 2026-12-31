# Refactor verification corpus

These fixtures pin stage-boundary behavior for ModelHike's refactor
verification suite (`tests/refactor_regression_tests.blood` and
`tests/refactor_property_tests.blood`).

| Fixture | Purpose | Key invariants pinned |
|---|---|---|
| `malformed_recovery.modelhike` | Malformed property (`** id ID`), malformed method, invalid annotation, and stray empty-paren tag (`#broken()`) followed by valid declarations. | First syntax diagnostic `E605` at the exact line/column/byte span (`line 10`, `col 1`, `bytes 69..77`), `BrokenEntity` stops at the malformed property, and `SurvivingEntity`, `SurvivingDto`, `Surviving Flow`, and `Surviving Rules` still parse/hydrate/lower. |
| `malformed_method.modelhike` | Malformed method signature (`~ broken method line (((`). | First syntax diagnostic `E606` with exact message. |
| `malformed_annotation.modelhike` | Invalid annotation line (`@ broken`) inside a module. | Validation diagnostic `E615` with exact message. |
| `malformed_tag.modelhike` | Empty-parentheses tag (`#blueprint()`) on a container header. | Syntax diagnostic `E621`. |
| `malformed_ownership.modelhike` | CodeLogic same-depth unowned `return` after `|> IF`. | Validation diagnostic `E618` with exact ownership message. |
| `unicode_crlf_spans.modelhike` | UTF-8 BOM, CRLF on lines 1–10, LF after, trailing newline, and multibyte UTF-8 (`café`, `日本語`, `—`) in descriptions/defaults near delimiters. | BOM is skipped (`container` starts at byte 8, line 2), byte offsets match the raw file, `line`/`col`/`line_content` are exact, and the intentional `W301` diagnostic lands on line 13 (`bytes 264..285`). |
| `precedence_duplicates_lowering.modelhike` | Duplicate type/property/method, submodule nesting, container pass-down APIs, module-level APIs, entity/DTO mixins and derived-property override, case-insensitive `@default`/`@constraint`, and opaque lowering items. | Warning order `W304, W305, W306, W301, W308`; hydrated kinds/mixins/DTO properties; API ordering; deterministic `ModelSpace.to_json()` and semantic fingerprint; IR source spans and field constraints; applied constraints resolve case-insensitively while default expressions remain explicit opaque coverage. |
| `semantics_adversarial.modelhike` | Repeated flow triggers across states and from the same state with distinct roles/guards, multi-input bounded integers, competing depth-1 counterexamples, tight state/depth cutoffs, decision-table comparators (`>=`, `<=`, `==`, `!=`, `-`), scoring, classification, and reject rules. | Deterministic BFS tie-breaking (`states=6`, `edges=7`, violation `entity:AdvEntity.quota:constraint0`, trace `advance@any(amount=0,quota=-1)`), `BfsExplorer` vs `IrVerifyModel` agreement and witness length, tight-cutoff counts, rule/decision-table outputs, and repeated-trigger dispatch behavior. |
| `mixed_realistic.modelhike` + `mixed_realistic.tconfig` | Realistic two-container, multi-module model combining entities, embedded types, DTOs, services, references, mixins, explicit/default APIs, CodeLogic, flows, rules, and decision tables with `api-port-start : 5200`. | Zero diagnostics, sequential top-level module ports (`5201`, `5202`), deterministic inline/container rendering (`ArtifactPlan` paths/tree/SHA-256-equivalent content), and safe persistence (dry-run, rollback, symlink rejection, strict publication gate/tamper checks). |
