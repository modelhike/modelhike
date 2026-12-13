# ModelHike Quickstart

> **Own the WHAT. Automate the HOW.**

ModelHike compiles a **Source Model** (a Markdown-inspired `.modelhike` file) into real source code through framework-specific **blueprints**. This guide takes you from nothing to generated code, then shows how to connect an AI agent, use the Swift library, and debug a pipeline run.

You're on a hike through your system's architecture. This is the trail map: short stops, each one checked against a real run.

- [1. Prerequisites](#1-prerequisites)
- [2. Install the CLI](#2-install-the-cli)
- [3. Write your first model](#3-write-your-first-model)
- [4. Validate](#4-validate)
- [5. Inspect before you generate](#5-inspect-before-you-generate)
- [6. Preview and generate](#6-preview-and-generate)
- [7. Change the target stack](#7-change-the-target-stack)
- [8. Bring in an AI agent (MCP)](#8-bring-in-an-ai-agent-mcp)
- [9. Use ModelHike as a Swift library](#9-use-modelhike-as-a-swift-library)
- [10. Work on the compiler and debug a run](#10-work-on-the-compiler-and-debug-a-run)
- [Where next](#where-next)

---

## 1. Prerequisites

ModelHike is cross-platform: macOS, Linux, and Windows.

| You want to… | You need |
|:-------------|:---------|
| Run the `modelhike` CLI, or use the Swift library | Swift **6.2** toolchain |
| Run the `modelhike-mcp` server, or do a plain `swift build` of the CLI repo | Swift **6.3** or newer (a current `swift-log`, pulled in by the MCP SDK, uses an attribute older compilers don't know) |
| Generate and build a Spring Boot or NestJS project | The usual tooling for that stack (Gradle and a JDK, or Node.js), plus MongoDB for the generated services |

Check your toolchain with `swift --version`.

---

## 2. Install the CLI

The `modelhike` command-line tool lives in the companion [**smart-cli**](https://github.com/modelhike/smart-cli) repository. It depends on this repository (the compiler core) and on [modelhike-blueprints](https://github.com/modelhike/modelhike-blueprints), and SwiftPM fetches both for you.

```bash
git clone https://github.com/modelhike/smart-cli.git
cd smart-cli
swift build --product modelhike
```

The binary is `.build/debug/modelhike` (`.build\debug\modelhike.exe` on Windows). The examples below use a shell variable for it:

```bash
CLI=$PWD/.build/debug/modelhike
$CLI --help
```

Build only the `modelhike` product with Swift 6.2. A bare `swift build` also builds the MCP server and needs Swift 6.3+ (see [section 8](#8-bring-in-an-ai-agent-mcp)).

---

## 3. Write your first model

Create a working folder and save this as `flights.modelhike`:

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

What you're looking at:

| Syntax | Meaning |
|:-------|:--------|
| `===` … `====` | The container (`APIs`) and its module fences. `+ Flight Module` adds a module to the container. |
| `#blueprint(...)` | The tag that picks the generation target. |
| `**` / `*` / `-` | Identity / required / optional property. |
| `Reference@Station` | A typed reference to another entity. |
| `@ apis::` | Scaffolds standard operations: `create`, `get-by-id`, `list`, `update`, `delete`. |
| `## list by …` | Adds a filtered list query. |

The full syntax is in the [DSL index](../DSL/README.md) and the [core DSL spec](../DSL/modelHike.dsl.md).

---

## 4. Validate

```bash
$CLI validate --input flights.modelhike
```

```
Valid: yes
Diagnostics: 0
Errors: 0
Warnings: 0
```

Now break it on purpose. Change `- aslot : String` to `- aslot : Slott` and validate again:

```
Valid: no
Diagnostics: 1
Errors: 0
Warnings: 1

- WARN [W301] Type 'Slott' referenced by property 'aslot' in 'Flight' not found. (flights.modelhike:12)
```

Every diagnostic carries a stable code, a source location, and suggestions. Add `--format json` to get them as structured data, and read the model from stdin with `--input -`. Exit codes are `0` success, `1` warnings, `2` errors, `3` parse failure, `4` generation failure. Code meanings are in [errorcodes.md](errorcodes.md).

Put the type back before moving on.

---

## 5. Inspect before you generate

```bash
$CLI explain --input flights.modelhike              # containers, modules, entities, API counts
$CLI inspect Flight --input flights.modelhike       # one entity: properties, APIs
$CLI what-depends-on Station --input flights.modelhike
$CLI list-types --input flights.modelhike
```

`what-depends-on Station` shows that `Flight` references it, which tells you what a rename or removal would affect. `preflight` runs a readiness checklist (types resolved, modules resolved, blueprint available and assigned) before you generate.

---

## 6. Preview and generate

```bash
# Preview only: nothing is written to your output folder
$CLI dry-run --input flights.modelhike --container APIs

# Write the files
$CLI generate --input flights.modelhike --container APIs --output ./generated
```

For this model, the Spring Boot blueprint produces a Gradle project of 38 files. Per entity you get a model class, an input type, a repository, a controller, one command or query class per operation, and an `Apis.http` request file. You also get a GraphQL schema, Docker files, and a PlantUML class diagram.

If you omit `--output`, files go to a `modelhike-output` folder next to the model.

The output is ordinary source code. Read it, test it, change it. Direct edits to generated files can be overwritten the next time you generate, so put recurring changes in the model or the blueprint.

---

## 7. Change the target stack

The container's `#blueprint(...)` tag picks the stack. Two official blueprints exist today:

| Blueprint | Output |
|:----------|:-------|
| `api-springboot-monorepo` | Spring Boot 3 + Java: GraphQL, reactive WebFlux, MongoDB |
| `api-nestjs-monorepo` | NestJS + TypeScript: REST, CQRS, MongoDB |

Switch by editing the tag, or by passing `--blueprint` (which also requires `--container`):

```bash
$CLI generate --input flights.modelhike --blueprint api-nestjs-monorepo --container APIs --output ./generated-nest
```

Blueprints differ in what they support, so check coverage before relying on a feature. Both official blueprints support `## list by`. The NestJS blueprint also expects a `common.modelhike` file beside the model that defines the shared types it uses: `CodedValue`, `Reference`, `ExtendedReference`, and `Audit`. The Spring Boot blueprint does not need this file. The NestJS blueprint's shared types are set up in [`getCommonTypes()`](../DevTester/DevMain.swift); copy that content into `common.modelhike`. Without it, the generated TypeScript does not compile.

Bring your own blueprints with `--blueprints <path>` or the `MODELHIKE_BLUEPRINTS` environment variable. Blueprint authoring is covered by the [TemplateSoup and SoupyScript spec](../DSL/templatesoup.dsl.md).

---

## 8. Bring in an AI agent (MCP)

AI can draft and refine the model. It never decides what the compiler generates. The `modelhike-mcp` server exposes the same capabilities as the CLI as structured tools over stdio, so an agent can validate, fix, explain, and only then generate.

Build it with Swift 6.3 or newer:

```bash
swift build --product modelhike-mcp
```

Register it with your MCP-aware editor or agent (Cursor, Windsurf, Claude Code, …):

```json
{
  "mcpServers": {
    "modelhike": {
      "command": "/absolute/path/to/smart-cli/.build/debug/modelhike-mcp",
      "transportType": "stdio"
    }
  }
}
```

The server provides these tools: `modelhike/validate`, `generate`, `dry-run`, `inline-generate`, `explain`, `inspect`, `what-depends-on`, `list-types`, `fix`, `preflight`, `list-blueprints`, and `dsl-schema-in-markdown`. The last one hands an agent the canonical DSL specification, so it can write valid models. See the [smart-cli docs](https://github.com/modelhike/smart-cli/tree/main/docs) for the schemas.

A typical loop: the agent drafts a model, validates it, fixes the diagnostics, explains what it is about to generate, and you approve the generation.

---

## 9. Use ModelHike as a Swift library

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/modelhike/modelhike.git", branch: "main")
]
```

Add `.product(name: "ModelHike", package: "modelhike")` to your target. The library has no third-party dependencies. Entry points are `Pipeline`, `Pipelines.codegen`, and `PipelineConfig`. `InlineModelLoader` and `InlineGenerationHarness` let you run models and blueprints that are defined in memory, which is handy for tests.

---

## 10. Work on the compiler and debug a run

```bash
git clone https://github.com/modelhike/modelhike.git
cd modelhike
swift build
swift test
```

`DevTester` is the development harness. It runs the full pipeline against a model folder and a blueprints folder that you configure in [`DevTester/Environment.swift`](../DevTester/Environment.swift). The paths are resolved relative to your Documents folder, and the harness generates the `APIs` container into `<model folder>/modelhike-output/APIs`.

```bash
swift run DevTester                 # run the pipeline
swift run DevTester --perf          # plus a per-phase timing report
```

The browser debugger lets you inspect a run: the generated file tree, template source next to output, an event trace, captured variables, and the model.

```bash
swift run DevTester --debug             # run first, then browse the session
swift run DevTester --debug-stepping    # live: events stream over WebSocket
```

Then open `http://localhost:4800`. Add `--debug-port=<port>` to change the port, `--no-open` to stop it opening a browser, and `--debug-dev` when you are editing the debugger UI itself (it serves the files from `DevTester/Assets`). Full guides: [VISUALDEBUG.md](debug/VISUALDEBUG.md), [DEBUGGING.md](debug/DEBUGGING.md).

---

## Where next

- **The language:** [DSL index](../DSL/README.md), [core spec](../DSL/modelHike.dsl.md), [worked examples](../DSL/detailed-examples.md)
- **Blueprints and templates:** [TemplateSoup and SoupyScript](../DSL/templatesoup.dsl.md)
- **The ideas behind it:** [modelhike.com](https://modelhike.com/) and the [FAQ](https://modelhike.com/faq.html), including when ModelHike is a poor fit
- **Questions and bugs:** [GitHub Issues](https://github.com/modelhike/modelhike/issues)

See you on the trail.
