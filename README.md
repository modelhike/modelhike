# ModelHike — The Source Model Compiler

> **Own the WHAT. Automate the HOW.**

ModelHike is a typed application modeling language and compiler. You describe your application in a **Source Model** (a Markdown-inspired `.modelhike` file). Framework-specific **blueprints** compile that model into real, readable source code.

This repository is the compiler core: the DSL parser, the in-memory model, the six-phase pipeline, the TemplateSoup / SoupyScript template engine, and the visual debugger. Product overview, FAQ, and the language tour live at **[modelhike.com](https://modelhike.com/)**.

---

## New here? The 60-second version

Application behavior ends up scattered across code. Take the rule *"when can a subscription be cancelled?"*: a route guard, a service check, a schema field, a test, and a feature flag each hold a piece of it. Source code says **HOW**. Nothing in the repo says **WHAT**.

| Layer | Artifact | Answers |
|:------|:---------|:--------|
| **WHY** | Intent | The purpose |
| **WHAT** | **Source Model** (`.modelhike`) | The domain, relationships, and supported behavior |
| **HOW** | Source code | The implementation |

Spec-driven development with AI makes the spec the source of truth, but the code is still re-guessed from prose on every run. **Model-Native Development** changes that: the model is typed, versioned, validated, and *compiled*. The same model, blueprint, and toolchain produce the same output. You review a few lines of model change instead of hundreds of generated files.

- **Declaration, not prose.** Entities, APIs, relationships, and rules live in one typed DSL.
- **Compilation, not generation.** Templates and scripts do the rendering. No LLM is involved when you compile.
- **AI in the loop, optional.** An AI agent can draft and refine models through the [Smart CLI / MCP server](https://github.com/modelhike/smart-cli). The compiler still decides what gets generated.
- **No code cage.** Output is conventional source code you can read, test, and change. Direct edits to generated files can be overwritten on regeneration, so keep recurring changes in the model or the blueprint.

Deterministic does not mean correct. Validation catches structural and semantic problems. It cannot tell you whether the model describes the right application, so tests and review still matter.

---

## Table of Contents

- [Try it](#try-it)
- [A model, end to end](#a-model-end-to-end)
- [How the compiler works](#how-the-compiler-works)
- [Template engine](#template-engine)
- [Blueprints](#blueprints)
- [The ModelHike ecosystem](#the-modelhike-ecosystem)
- [Using the Swift library](#using-the-swift-library)
- [Developing in this repository](#developing-in-this-repository)
- [Visual debugger](#visual-debugger)
- [Documentation](#documentation)
- [Current state](#current-state)
- [Contributing](#contributing)
- [License](#license)

---

## Try it

The `modelhike` command-line tool is built from the companion [**smart-cli**](https://github.com/modelhike/smart-cli) repository, not from this one. It pulls in this library and the official blueprints as Swift package dependencies.

**Requirements:** a Swift 6.2 toolchain on macOS, Linux, or Windows. (`modelhike-mcp`, the MCP server in the same repo, needs Swift 6.3+.)

```bash
git clone https://github.com/modelhike/smart-cli.git
cd smart-cli
swift build --product modelhike
```

Save the model below as `flights.modelhike`, then validate it, preview the output, and generate:

```bash
CLI=.build/debug/modelhike

$CLI validate --input flights.modelhike
$CLI dry-run  --input flights.modelhike --container APIs
$CLI generate --input flights.modelhike --container APIs --output ./generated
```

Notes:

- `dry-run` previews the generated files and writes nothing to your output folder. `generate` persists them.
- When a model has no `#blueprint(...)` tag, pass `--blueprint <name>` together with `--container`.
- Every command can read the model from stdin (`--input -`) and print structured output (`--format json`). Exit codes are `0` success, `1` warnings, `2` errors, `3` parse failure, `4` generation failure.
- Build with `swift build --product modelhike`. A bare `swift build` also builds the MCP server and its test client, whose dependencies (a current `swift-log`) need Swift 6.3 or newer. On Windows the binary is `.build\debug\modelhike.exe`.

For a guided walkthrough (inspecting, switching blueprints, connecting an AI agent), see the [Quickstart](Docs/quickstart.md). Full command reference: [smart-cli docs](https://github.com/modelhike/smart-cli/tree/main/docs).

---

## A model, end to end

```modelhike
===
APIs #blueprint(api-springboot-monorepo)
====
+ Flight Module

=== Flight Module ====

Flight
==============
** id : ID
* arrival Station : Reference@Station
- aslot : String
- arrival Status : String
* flight Key : String

# APIs ["/flight"]
@ apis:: create, delete, list, get-by-id
## list by arrival Station
#

Station
==============
** id : ID
* code : String
```

| Syntax | Meaning |
|:-------|:--------|
| `=== … ===` | Container and module fences. `+ Flight Module` adds a module to the container. |
| `#blueprint(...)` | Tag that selects the blueprint (the generation target). |
| `**` / `*` / `-` | Identity / required / optional property. |
| `Reference@Station` | Typed reference to another entity. |
| `@ apis::` | Scaffolds standard API operations (`create`, `get-by-id`, `list`, `update`, `delete`). |
| `## list by …` | Generates a filtered list query. |

With `api-springboot-monorepo`, this 24-line model compiles to a Gradle project containing, for each entity, a model class, input type, repository, controller, per-operation command and query classes, and an `Apis.http` request file. It also produces a GraphQL schema, Docker files, and a PlantUML class diagram: 38 files when run with the commands above.

The model can also hold behavior (typed methods with fenced logic blocks, rules, flows, and more). That behavior is described in the [DSL docs](DSL/README.md). What a given blueprint emits for a declaration depends on that blueprint, so check the blueprint before relying on a feature.

Validation reports problems as structured diagnostics with stable codes and source locations. Referencing a type that doesn't exist, for instance, reports:

```
WARN [W301] Type 'Slott' referenced by property 'aslot' in 'Flight' not found. (flights.modelhike:12)
```

---

## How the compiler works

```
Discover → Load → Hydrate → Validate → Render → Persist
```

| Phase | What it does |
|:------|:-------------|
| **Discover** | Finds the `.modelhike` files in the model folder. A `common.modelhike` file holds shared types and is loaded first. |
| **Load** | Parses the DSL into an in-memory model (containers, modules, entities, DTOs, UIViews, flows, rules, printables, configs, hierarchy sections, agents). A `main.tconfig` file in the model folder supplies key-value variables for the blueprint. |
| **Hydrate** | Post-load refinement: type classification, annotation cascade, port assignment. |
| **Validate** | Semantic checks (unresolved types and module references, duplicate type, property, and method names, missing blueprint tags) reported as structured diagnostics. Most checks emit warnings rather than halting the run. |
| **Render** | Loads the container's blueprint and runs its `main.ss` entry point to produce output files. |
| **Persist** | Writes the generated files to the output directory. |

Pipelines are assembled from composable passes in [`Sources/Pipelines`](Sources/Pipelines) (see `Pipelines.codegen`). Tools such as the Smart CLI run partial pipelines (for example, stopping before Render for `validate`). Diagnostic codes are listed in [Docs/errorcodes.md](Docs/errorcodes.md).

---

## Template engine

Blueprints are written in **TemplateSoup** and **SoupyScript**.

| Piece | Description |
|:------|:------------|
| **`.teso` files** | Templates with `{{ expression }}` blocks and `:statement` script lines. |
| **`.ss` files** | SoupyScript: loops, conditionals, variables, functions, and file and folder operations. `main.ss` is the blueprint entry point. |
| **Modifiers** | Inline transforms such as `{{ name \| lowercase }}`. A blueprint can add its own by dropping `.teso` files with front matter into `_modifiers_/`. |

Specification: [DSL/templatesoup.dsl.md](DSL/templatesoup.dsl.md).

---

## Blueprints

A **blueprint** is a folder of templates, scripts, and static files that targets one stack. Blueprints are not part of this repository. The official ones live in [**modelhike-blueprints**](https://github.com/modelhike/modelhike-blueprints).

| Blueprint | Output |
|:----------|:-------|
| `api-nestjs-monorepo` | NestJS + TypeScript monorepo: REST, CQRS, MongoDB, Yup validation, PlantUML diagrams |
| `api-springboot-monorepo` | Spring Boot 3 + Java: GraphQL, reactive WebFlux, MongoDB, PlantUML diagrams |

A container picks its blueprint with `#blueprint(name)` and can override its output folder with `#output-folder(name)`. Blueprints differ in what they support, so the same model is not guaranteed to produce equivalent behavior across blueprints. For example, both official blueprints support `## list by`. The NestJS output also needs a `common.modelhike` file beside the model that defines the shared types it uses (see the [Quickstart](Docs/quickstart.md#7-change-the-target-stack)). Custom blueprints can be loaded from a local folder.

---

## The ModelHike ecosystem

| Repository | Provides |
|:-----------|:---------|
| **modelhike** (this repo) | The `ModelHike` Swift library and the `DevTester` development harness with the visual debugger |
| [**smart-cli**](https://github.com/modelhike/smart-cli) | The `modelhike` command-line tool and the `modelhike-mcp` server (stdio MCP tools for Cursor, Windsurf, Claude Code, and other agents) |
| [**modelhike-blueprints**](https://github.com/modelhike/modelhike-blueprints) | Official blueprints and the `ModelHike.Blueprints` Swift package |

---

## Using the Swift library

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/modelhike/modelhike.git", branch: "main")
]
```

then add `.product(name: "ModelHike", package: "modelhike")` to your target.

The `ModelHike` library has no third-party dependencies. It is built with Swift 6 strict concurrency (actors and `Sendable` types). The `DevTester` executable in this repo additionally uses SwiftNIO for the debug server.

Core entry points are `Pipeline`, `Pipelines.codegen`, and `PipelineConfig`. For tests and tools, `InlineModelLoader` and `InlineGenerationHarness` run models and blueprints defined in memory.

---

## Developing in this repository

```bash
git clone https://github.com/modelhike/modelhike.git
cd modelhike
swift build
swift test
```

| Path | Contents |
|:-----|:---------|
| `Sources/` | The `ModelHike` library: `Modelling/` (parser and model), `Scripting/` and `CodeGen/` (template engine), `Pipelines/`, `Workspace/`, `Debug/` |
| `DSL/` | Canonical DSL specifications, bundled as package resources |
| `DevTester/` | Development executable and debug server |
| `Tests/` | Test suites |
| `Docs/` | Debugging guides, error codes, ADRs |

### Running DevTester

`DevTester` runs the full pipeline against a local model folder and a local blueprints folder. The paths are hardcoded in [`DevTester/Environment.swift`](DevTester/Environment.swift) and resolve relative to your Documents folder, so edit them to match your machine before running:

```bash
swift run DevTester
```

It currently generates the `APIs` container (`DevTester/DevMain.swift`). Pass `--perf` to print per-phase timings. To work on the compiler itself, point `localBlueprintsPath` at a checkout of [modelhike-blueprints](https://github.com/modelhike/modelhike-blueprints) (`Sources/Resources/blueprints`).

---

## Visual debugger

`DevTester` includes a browser-based debugger for inspecting a pipeline run. It is mostly useful when developing blueprints and the compiler.

```bash
# Post-mortem: run the pipeline, then browse the session
swift run DevTester --debug

# Live: stream events over WebSocket while the pipeline runs
swift run DevTester --debug-stepping
```

Then open `http://localhost:4800`.

| Capability | Description |
|:-----------|:------------|
| **File tree** | All generated files |
| **Split view** | Template source beside generated output |
| **Event trace** | Click events to jump to source locations |
| **Variable inspector** | State captured at each generation point |
| **Model browser** | Containers, modules, entities |
| **Expression evaluation** | Try expressions in the footer |
| **Live streaming and stepper** | WebSocket events and breakpoints in stepping mode |

| Flag | Description |
|:-----|:------------|
| `--debug` | Post-mortem mode |
| `--debug-stepping` | Live mode: the server starts first and events stream over WebSocket |
| `--debug-port=<port>` | HTTP port (default `4800`) |
| `--debug-dev` | Serve the UI from `DevTester/Assets` instead of bundled resources, for editing the debugger itself |
| `--no-open` | Don't open the browser automatically |
| `--perf` | Print a timing report after the run |

Guides: [VISUALDEBUG.md](Docs/debug/VISUALDEBUG.md), [DEBUGGING.md](Docs/debug/DEBUGGING.md), [WEBSOCKET_PROTOCOL.md](Docs/debug/WEBSOCKET_PROTOCOL.md).

---

## Documentation

| Document | Description |
|:---------|:------------|
| [Quickstart](Docs/quickstart.md) | Step-by-step: install the CLI, write a model, validate, generate, connect an AI agent, debug |
| [DSL index](DSL/README.md) | The DSL family and how the syntaxes compose |
| [Core DSL spec](DSL/modelHike.dsl.md) | Entities, properties, APIs, annotations, tags |
| [Code logic](DSL/codelogic.dsl.md) | Fenced method-body logic |
| [TemplateSoup & SoupyScript](DSL/templatesoup.dsl.md) | Template engine and scripting language |
| [Flow](DSL/flow.dsl.md) · [Rules](DSL/rules.dsl.md) · [Printable](DSL/printable.dsl.md) · [Config](DSL/config.dsl.md) · [UIView](DSL/uiview.dsl.md) · [Hierarchy](DSL/hierarchy.dsl.md) · [Agent](DSL/agent.dsl.md) | Extended DSLs |
| [Detailed examples](DSL/detailed-examples.md) | Larger worked models |
| [Error codes](Docs/errorcodes.md) | Stable diagnostic and error codes |
| [ADRs](Docs/ADRs.md) | Architecture decision records |
| [AGENTS.md](AGENTS.md) | Detailed architecture reference for contributors and coding agents |
| [FAQ](https://modelhike.com/faq.html) | Common questions, including when ModelHike is a poor fit |

---

## Current state

**Working**

- DSL parser for containers, modules, entities, DTOs, UIViews, flows, rules, printables, configs, hierarchy sections, and agents
- Six-phase pipeline with structured validation diagnostics
- TemplateSoup + SoupyScript engine with blueprint-defined modifiers
- NestJS and Spring Boot blueprints
- `modelhike` CLI and MCP server (in smart-cli)
- Visual debugger with live stepping

**Direction** (not shipped)

- Modeling outcomes and constraints, such as a payment being authorized or a refund staying within limits, without prescribing every algorithm
- A packaged CLI distribution
- VS Code extension
- Plugin system for the Transform phase

---

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/modelhike/modelhike/issues). Run `swift test` before opening a pull request, and keep the DSL specs in `DSL/` in sync with any syntax change.

## License

MIT. See [LICENSE](LICENSE). Third-party notices: [CREDITS.md](CREDITS.md).
