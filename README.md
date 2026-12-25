# modelhike

The core ModelHike compiler package: a deterministic `.modelhike` DSL parser, semantic model space, TemplateSoup/SoupyScript rendering engine, six-phase code-generation pipeline, Canonical Semantic IR, finite-state verification engine, and offline WebAssembly playground bridge.

ModelHike compiles an intentional architecture and domain model into deterministic artifacts. The package is designed so the pure compiler core can run in memory, on a host filesystem, or inside WebAssembly with no network or ambient service dependency.

---

## Why `modelhike`?

- **One source of truth:** architecture containers, modules, entities, DTOs, APIs, workflows, rules, UI views, printables, agents, and generation configuration are represented in one line-oriented DSL.
- **Deterministic generation:** blueprints execute through a controlled SoupyScript/TemplateSoup engine and produce an in-memory `ArtifactPlan` before any host write occurs.
- **Explicit effect boundaries:** parsing, hydration, rendering, lowering, interpretation, and exploration are pure; filesystem and process effects are isolated behind small public APIs.
- **Verification-first semantics:** flows, rules, constraints, roles, guards, and integer inputs lower into Canonical Semantic IR — and from there into compilable Blood reference code (`RefEmitter.emit`), dual-explorer finite verification (`IrVerifyModel` on Blood's `verify` package cross-checked against `BfsExplorer`), and seeded property-based testing with strict tape replay (`verify.check` / `std.Tape.replaying_strict`).
- **Behavioral assurance stack:** `BehavioralDiff` compares model revisions with witness paths and change-review questions, `ConformanceRunner` differentially checks Node.js targets against the reference interpreter, `RuntimeMonitor` observes runtime event streams against model semantics, `BusinessDocGenerator` emits source-linked business documentation, and `GatePolicy` + `StrictPublisher` gate publication behind fail-closed evidence evaluation.
- **Offline playground:** the same core is exposed through a deterministic canonical-JSON request/response protocol and WASM ABI for browser workers.

---

## Using the package

Blood package setup, dependency declarations, API quick-start examples, build/test commands, devtester usage, and DSL embedding regeneration are documented in [Using modelhike with Blood](docs/using-with-blood.md). The package file map is in [REPO.md](.repo/REPO.md).

---

## Subsystems

| Guide | Contents |
|---|---|
| [Architecture](docs/architecture.md) | Layering, arena model, typed IDs, foundation modules, devtester, fixtures |
| [Modelling and DSL](docs/modelling-and-dsl.md) | Input loading, parsing, `ModelSpace`, types, containers, entities, APIs, code logic, extended DSL objects |
| [Pipeline and diagnostics](docs/pipeline-and-diagnostics.md) | Load→persist stages, hydration, validation, rendering, diagnostics, publishing |
| [Scripting and templates](docs/scripting-and-templates.md) | TemplateSoup/SoupyScript execution, front matter, statements, expressions, modifiers, wrappers, blueprints |
| [Semantics and verification](docs/semantics-and-verification.md) | Artifact-family architecture, Canonical IR, interpreter, dual-explorer verification, property testing, Blood reference emission, diffing, conformance, monitoring, evidence gates, strict publication |
| [WASM playground](docs/wasm-playground.md) | Offline compute architecture, `Playground.handle` methods, canonical JSON, WASM ABI, worker protocol |

---

## Canonical DSL specifications

The canonical specifications are shipped inside the package under `dsl/`; the core schema texts are embedded into `src/embedding/dsl_embedded.blood`. Read these as the source of truth for grammar details:

| Specification | Scope |
|---|---|
| [modelHike.dsl.md](dsl/modelHike.dsl.md) | Core architecture and domain modelling language |
| [flow.dsl.md](dsl/flow.dsl.md) | Flow and workflow DSL |
| [rules.dsl.md](dsl/rules.dsl.md) | Rules and decision logic DSL |
| [config.dsl.md](dsl/config.dsl.md) | Configuration object DSL |
| [printable.dsl.md](dsl/printable.dsl.md) | Printable/report DSL |
| [uiview.dsl.md](dsl/uiview.dsl.md) | UI view DSL |
| [agent.dsl.md](dsl/agent.dsl.md) | Agent component DSL |
| [hierarchy.dsl.md](dsl/hierarchy.dsl.md) | Hierarchy DSL |
| [attached-sections.dsl.md](dsl/attached-sections.dsl.md) | Attached API/hierarchy sections |
| [codelogic.dsl.md](dsl/codelogic.dsl.md) | Method body and structured code logic |
| [templatesoup.dsl.md](dsl/templatesoup.dsl.md) | TemplateSoup `.teso` expressions/templates and SoupyScript `.ss` statements |

`DslSchema.bundled()` returns the embedded schema text fields `model_hike_dsl`, `code_logic_dsl`, and `template_soup_dsl` for programmatic access.

---

## Project layout

[REPO.md](.repo/REPO.md) maps the package directories, generated files, and module responsibilities.

---

## Documentation map

Start with [architecture](docs/architecture.md) for package boundaries, then [modelling and DSL](docs/modelling-and-dsl.md) for the input model. Use [pipeline and diagnostics](docs/pipeline-and-diagnostics.md) when compiling or generating, [scripting and templates](docs/scripting-and-templates.md) when writing blueprints, [semantics and verification](docs/semantics-and-verification.md) when reasoning about behavior, and [WASM playground](docs/wasm-playground.md) when embedding the offline playground. Use [Using modelhike with Blood](docs/using-with-blood.md) for package integration, executable examples, and verification commands.

---

## Contributing and security

See [CONTRIBUTING.md](.github/CONTRIBUTING.md), [SECURITY.md](.github/SECURITY.md), and [CODE_OF_CONDUCT.md](.github/CODE_OF_CONDUCT.md). Third-party attribution is in [CREDITS.md](CREDITS.md).

## License

This package is licensed under the [MIT License](LICENSE).
