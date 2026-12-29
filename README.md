<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/modelhike-logo-dark.svg">
  <img src=".github/assets/modelhike-logo.svg" alt="ModelHike" width="260">
</picture>

# ModelHike

**Own the WHAT. Automate the HOW.**

Describe your application in a short, typed text file.<br>
ModelHike checks it and compiles it into real, readable source code.

[![License: MIT](https://img.shields.io/badge/license-MIT-223b57.svg)](LICENSE)
[![Blood](https://img.shields.io/badge/built_with-blood-b69747.svg)](https://github.com/anomalyco/blood)
[![Version 0.2.0](https://img.shields.io/badge/version-0.2.0-08132c.svg)](.repo/CHANGELOG.md)

[Quick start](#quick-start) · [Language](dsl/README.md) · [Blueprints](#blueprints) · [Documentation](#documentation) · [Website](https://modelhike.com/) · [FAQ](https://modelhike.com/faq.html)

</div>

---

## 24 lines in, 54 files out

<table>
<tr>
<th align="left">You write: <code>flights.modelhike</code></th>
<th align="left">You get: a NestJS project</th>
</tr>
<tr>
<td valign="top">

```text
===
APIs #blueprint(api-nestjs-monorepo)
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

</td>
<td valign="top">

```text
apps/flightmodule/src/
├── flight/
│   ├── controller.ts
│   ├── controller.test.ts
│   ├── crud/
│   │   ├── create.flight.ts
│   │   └── list-flights-by-arrival-station.ts
│   ├── requests.http
│   └── validator.ts
└── station/          the same, for Station
libs/domain-models/   typed domain classes
libs/validation/      Yup schemas
docs/class-diag/      PlantUML diagram
Dockerfile, docker-compose, npm scripts
```

</td>
</tr>
</table>

The target stack is one tag. Change `#blueprint(...)` and the same model compiles to something else:

| Blueprint | You get | Files from this model |
|:--|:--|--:|
| `api-nestjs-monorepo` | NestJS + TypeScript: REST, CQRS, MongoDB, Yup validation, Jest | 54 |
| `api-springboot-monorepo` | Spring Boot + Java: GraphQL, reactive WebFlux, MongoDB | 39 |
| `web-react-app` | Vite + React + TypeScript: typed models, mock data, views | 12 |

No LLM runs when you compile. With the same model, blueprint, settings, and toolchain, the generated files are byte-for-byte identical.

## Why ModelHike

*When can a subscription be cancelled?* In most codebases, a route guard, a service check, a schema field, a test, and a feature flag each hold part of the answer. Source code says **how**. Nothing in the repository says **what**.

| Layer | Artifact | Answers |
|:--|:--|:--|
| **WHY** | Intent | What is this for? |
| **WHAT** | **Source Model** (`.modelhike`) | What exists, how is it related, and what is it allowed to do? |
| **HOW** | Source code | How is that implemented? |

When a spec is prose and an AI agent generates the implementation, the agent has to interpret it each time. **Model-Native Development** makes the model part of your source: typed, versioned, validated, and compiled.

- **Review the decision.** Read a few lines of model change before you look at hundreds of generated ones.
- **Keep AI where it helps.** An agent can draft and refine the model. The compiler decides what gets generated.
- **Change the stack, keep the model.** Your domain lives apart from the framework that implements it.
- **No code cage.** The output is ordinary source code you can read, test, and change.

> [!NOTE]
> Deterministic does not mean correct. ModelHike catches structural and semantic mistakes, but it cannot tell you whether you modeled the right application. Tests and review still matter. See [when ModelHike is a poor fit](https://modelhike.com/faq.html).

## Quick start

**You need** Blood (the package manifest pins the exact toolchain; Blood selects it automatically), Clang 16 or newer, and macOS 15+ (Apple silicon) or Linux (x86-64-v3 or arm64).

**1. Build the command-line tool.** It lives in [modelhike-cli](https://github.com/modelhike/modelhike-cli) and brings this compiler and the official blueprints with it.

```sh
git clone --branch v0.2.0 https://github.com/modelhike/modelhike-cli.git
cd modelhike-cli
mkdir -p bin
blood build modelhike_cli.main -o bin/modelhike
```

**2. Save the model above** as `flights.modelhike` in the same folder.

**3. Check it, preview it, generate it.**

```sh
bin/modelhike validate --input flights.modelhike
bin/modelhike dry-run  --input flights.modelhike --container APIs
bin/modelhike generate --input flights.modelhike --container APIs --output ./generated
```

`dry-run` shows the full file tree and writes nothing. `generate` writes the project to `./generated/APIs`.

**4. Build it and run the generated tests** with Node.js 20.14 or newer:

```sh
(
  cd generated/APIs &&
  npm install --ignore-scripts &&
  npm run build &&
  npm test -- --coverage=false
)
```

All 16 generated tests pass without a database. The coverage flag is for the tagged `v0.2.0` scaffold; current blueprint sources run plain `npm test`. The [Quickstart guide](docs/quickstart.md) shows how to [start the API with MongoDB](docs/quickstart.md#run-the-api) and [try all four blueprints](docs/quickstart.md#7-change-the-target-stack).

> [!IMPORTANT]
> Generated projects are starting points, not hardened deployments. Review dependencies, authentication, authorization, secrets, CORS, and network exposure before you ship. Regenerating can overwrite direct edits, so make recurring changes in the model or the blueprint.

## Read the language in two minutes

| Syntax | Meaning |
|:--|:--|
| `===` … `====` | Fences around a container. `=== Name ===` starts a module. |
| `+ Flight Module` | Adds a module to the container. |
| `#blueprint(...)` | Chooses what the container compiles to. |
| `Flight` over `======` | Declares an entity. |
| `**`  `*`  `-` | Identity, required, and optional properties. |
| `Reference@Station` | A typed reference to another entity. |
| `@ apis::` | Standard operations: `create`, `get-by-id`, `list`, `update`, `delete`. |
| `## list by …` | A filtered list query. |

A model can hold much more than data. Each kind of thing has its own underline, so you can tell what you are looking at before you read a word:

| Underline | Declares | Guide |
|:--|:--|:--|
| `======` | Entities, properties, APIs, and architecture | [Core language](dsl/modelHike.dsl.md) |
| `/===/` | DTOs: the fields an API exposes | [Core language](dsl/modelHike.dsl.md) |
| `------` | Methods, with structured logic | [Code logic](dsl/codelogic.dsl.md) |
| `>>>>>>` | Lifecycles and workflows | [Flow](dsl/flow.dsl.md) |
| `??????` | Business rules, decision tables, and scoring | [Rules](dsl/rules.dsl.md) |
| `/;;;;;/` | Screens, bindings, and actions | [UI views](dsl/uiview.dsl.md) |
| `/#####/` | Invoices, reports, and other documents | [Printables](dsl/printable.dsl.md) |
| `::::::` | Calendars, number sequences, and currencies | [Config](dsl/config.dsl.md) |
| `~~~~~~` | AI agents, tools, and guardrails | [Agents](dsl/agent.dsl.md) |
| `++++++` | Databases, caches, and brokers | [Core language](dsl/modelHike.dsl.md) |

You can also attach sections to an entity, such as [`# APIs`](dsl/attached-sections.dsl.md) and [`# Hierarchy`](dsl/hierarchy.dsl.md). The [language index](dsl/README.md) shows how the pieces fit together, and the [worked examples](dsl/detailed-examples.md) cover 36 kinds of application logic.

What a declaration generates depends on the blueprint. Check the [blueprint catalog](https://github.com/modelhike/modelhike-blueprints/blob/main/docs/blueprints-catalog.md) before you rely on a feature.

## What you can do with a model

### Catch mistakes before there is any code

Misspell a type, and `validate` tells you where:

> `WARN [W301] Type 'Statoin' referenced by property 'aslot' in 'Flight' not found. (flights.modelhike:12)`

With `--format json`, the same diagnostic suggests `Station`. `modelhike fix` applies the suggestion and prints the corrected model.

### See what a change will break

```sh
bin/modelhike what-depends-on Station --input flights.modelhike --change rename --new-name Airport
```

```text
Entity: Station
Dependents:
  - Flight — property arrival Station constraint target [kind: constraintRef]
    type: Station
  - Flight — property arrival Station [kind: propertyType]
    type: Ref@Station
```

The full output also lists the exact edit each dependent needs.

### Explore behavior without writing code

Declare who may do what, and when:

```text
Subscription Lifecycle
>>>>>>>>>>>>>>>>>>>>>>
state TRIAL
state ACTIVE
state PAST_DUE
state CANCELLED
[*] --> TRIAL
\__ TRIAL -> ACTIVE : activate [customer]
\__ ACTIVE -> PAST_DUE : paymentFailed [billing]
\__ PAST_DUE -> ACTIVE : pay [customer]
\__ ACTIVE -> CANCELLED : cancel [customer]
```

Now you can ask the model when a subscription can be cancelled:

| Try to cancel | Answer |
|:--|:--|
| During the trial | Rejected: `transition 'cancel' requires state 'ACTIVE', current state is 'TRIAL'` |
| While active, as `support` | Rejected: `actor role 'support' is not permitted for transition 'cancel'` |
| While active, as `customer` | Accepted |
| After a failed payment | Rejected: `transition 'cancel' requires state 'ACTIVE', current state is 'PAST_DUE'` |

Should a customer with a failed payment be able to cancel? That is a product decision, and now you can see it before it ships.

Run `bin/modelhike wasm-playground` to try this in your browser at `http://127.0.0.1:4801`. Paste the [complete model](docs/quickstart.md#8-explore-behavior-in-the-playground), step through events, and view the state graph. The playground runs on your machine and works offline.

### Give an AI agent a compiler to work with

An agent can use the same non-interactive commands you do. Model commands accept `--format json` for structured results.

```sh
bin/modelhike dsl-schema-in-markdown                              # teach the agent the language
cat flights.modelhike | bin/modelhike validate --input - --format json
```

| Exit code | `0` | `1` | `2` | `3` | `4` | `64` |
|:--|:--|:--|:--|:--|:--|:--|
| **Meaning** | Success | Warnings | Errors | Parse failure | Generation failure | Usage error |

See the [v0.2.0 CLI reference](https://github.com/modelhike/modelhike-cli/blob/v0.2.0/docs/cli-reference.md) for all 14 commands.

## How it works

```mermaid
flowchart LR
    M["Source Model<br/>.modelhike"] --> P["Load and parse"] --> H["Hydrate"] --> V["Validate"] --> R["Render"] --> S["Persist"] --> C["Source code"]
    B["Blueprint"] --> R
```

| Stage | What happens |
|:--|:--|
| **Load and parse** | Reads your `.modelhike` files into one in-memory model. |
| **Hydrate** | Links references, classifies types, assigns ports, and applies annotations to build the API list. |
| **Validate** | Reports unresolved types and references, duplicate names, invalid syntax, and more, with [stable codes](docs/pipeline-and-diagnostics.md#diagnostic-code-catalog) and source locations. |
| **Render** | Runs the blueprint named by the container's tag and builds every output file in memory. |
| **Persist** | Writes the files. A preview stops before this stage. |

Validation can report warnings without stopping the pipeline. Check the exit code and diagnostics before relying on generated files; some warnings, such as unresolved types, can lead to render errors.

Point `--input` at a folder to load every model directly inside it. Subfolders are not searched. Two optional files have special roles:

- **`common.modelhike`** holds types shared by all your models, such as an `Audit` block. `Reference`, `ExtendedReference`, and `CodedValue` are built in.
- **`main.tconfig`** holds settings for the blueprint, such as a product name, package prefix, or database URL.

### Blueprints

A blueprint is a folder of templates, scripts, and static files for one stack. The official ones ship in [modelhike-blueprints](https://github.com/modelhike/modelhike-blueprints). To use your own, pass `--blueprints <folder>` or set `MODELHIKE_BLUEPRINTS`. A container can also set its output folder with `#output-folder(name)`.

Blueprints use two small languages, both covered in the [template specification](dsl/templatesoup.dsl.md):

| Piece | Role |
|:--|:--|
| **TemplateSoup** (`.teso`) | Templates with `{{ expression }}` output and `:` script lines |
| **SoupyScript** (`.ss`) | Loops, conditions, functions, and file operations. Every blueprint starts at `main.ss`. |
| **Modifiers** | Inline transforms such as `{{ name \| snakecase }}`. Add your own in `_modifiers_/`. |

## Beyond code generation

The compiler can also treat a model's lifecycles and rules as something to test. These features are available from the library, and the playground exposes a subset. They are not CLI commands yet.

| Feature | What it gives you | Start with |
|:--|:--|:--|
| **Model checking** | Explores reachable states under a finite profile and shows the steps to a violation. Two independent explorers can cross-check each other. | `BfsExplorer`, `IrVerifyModel` |
| **Property testing** | Checks authored properties with seeded inputs and can replay failures exactly. | `verify.check`, `std.Tape.replaying_strict` |
| **Behavioral diff** | Compares two versions of a model and shows a path where they behave differently. | `BehavioralDiff` |
| **Reference code** | Emits standalone Blood code for supported lifecycles and constraints. | `RefEmitter.emit` |
| **Conformance** | Runs a generated Node.js harness and compares it with the model, step by step. | `ConformanceRunner` |
| **Runtime monitoring** | Checks a stream of events against the model. | `RuntimeMonitor` |
| **Business documentation** | Writes readable documentation linked to the lines it came from. | `BusinessDocGenerator` |
| **Gated publishing** | Lets library hosts require valid evidence before publishing artifacts. | `GatePolicy`, `StrictPublisher` |

Coverage has limits, and anything the compiler cannot interpret is reported rather than skipped. [Semantics and verification](docs/semantics-and-verification.md) lists exactly what is supported.

## Use it as a library

This repository is the compiler core, a [Blood](https://github.com/anomalyco/blood) package you can embed in your own tools. From a Blood package named `my_app`, add the dependency:

```sh
blood pkg add github:modelhike/modelhike@v0.2.0 \
  --caps=Env,Fs,Process --allow-ffi
blood pkg lock
```

Put this program in `src/main.blood`:

```blood
namespace my_app

priv const SHOP: str = """
===
Shop API
====
+ Ordering

=== Ordering ===

Order
=====
** id: ID
* status: String
"""

pub fn main() -> u8 needs { std.sys.Stdio } {
    let input = modelhike.InlineModelLoader.single("shop.modelhike", SHOP).load()

    let parsed = modelhike.ModelFileParser.parse_loaded(input.clone())
    let hydrated = modelhike.HydrateModelsPass.hydrate(move parsed)
    let model = modelhike.PassDownAndProcessAnnotationsPass.run(move hydrated)
    let diagnostics = modelhike.ValidateModelsPass.validate(model, move input)

    std.sys.Stdio.eprintln("${model.entities.len()} entity, ${diagnostics.len()} diagnostics")
    0u8
}
```

In a package named `my_app`, `blood run my_app.main` prints `1 entity, 0 diagnostics`.

Parsing, validation, and rendering are pure functions. Files and processes are touched only when you call the functions that do so. For rendering, publishing, and verification examples, see [Using modelhike with Blood](docs/using-with-blood.md).

## The ModelHike family

| Repository | What it provides |
|:--|:--|
| **modelhike** (you are here) | The language, compiler core, template engine, and verification library |
| [**modelhike-cli**](https://github.com/modelhike/modelhike-cli) | The `modelhike` command, an embeddable engine, and the offline playground |
| [**modelhike-blueprints**](https://github.com/modelhike/modelhike-blueprints) | The official Spring Boot, NestJS, and React blueprints |
| [**regex_builder**](https://github.com/modelhike/regex_builder) | The regular-expression builder used by the parser |
| [**modelhike-monorepo**](https://github.com/modelhike/modelhike-monorepo) | A workspace for changes that span several packages |

## Documentation

| I want to… | Read |
|:--|:--|
| Go from nothing to generated code | [Quickstart](docs/quickstart.md) |
| Learn the language | [Language index](dsl/README.md) · [Core language](dsl/modelHike.dsl.md) · [Worked examples](dsl/detailed-examples.md) |
| Look up a command or flag | [CLI reference](https://github.com/modelhike/modelhike-cli/blob/v0.2.0/docs/cli-reference.md) |
| Look up an error code | [Diagnostic codes](docs/pipeline-and-diagnostics.md#diagnostic-code-catalog) |
| Write or change a blueprint | [Scripting and templates](docs/scripting-and-templates.md) · [Authoring guide](https://github.com/modelhike/modelhike-blueprints/blob/main/docs/authoring-and-embedding.md) |
| Embed the compiler | [Using modelhike with Blood](docs/using-with-blood.md) |
| Verify behavior | [Semantics and verification](docs/semantics-and-verification.md) |
| Embed the playground | [WASM playground](https://github.com/modelhike/modelhike-blueprints/blob/main/docs/wasm-playground.md) |
| Understand the internals | [Architecture](docs/architecture.md) · [Modelling and DSL](docs/modelling-and-dsl.md) · [Pipeline and diagnostics](docs/pipeline-and-diagnostics.md) |
| Find a file, or point a coding agent at the repo | [Package layout](.repo/REPO.md) · [AGENTS.md](AGENTS.md) |

The `*.dsl.md` files in `dsl/` are the source of truth for the grammar. Programs can read the core, code logic, and template specifications with `DslSchema.bundled()`.

## Project status

ModelHike is at version 0.1.0, and Blood is itself a pre-release language. Expect changes.

| Works today | Not in this release |
|:--|:--|
| Parsing and structured validation for core and supported extended syntax | CLI commands for verification and behavioral diffs |
| Three official blueprints, plus your own | Conformance checks for Java, React, and databases |
| 14 CLI commands, with JSON output from all but the playground server | Prebuilt CLI downloads |
| Offline playground | An MCP server (agents use the CLI) and a VS Code extension |
| Bounded verification of lifecycles, constraints, and supported rules | General-purpose outcome modeling beyond the supported rules and constraints |

The tagged `v0.2.0` quick start uses the released NestJS bundle. The [current-source walkthrough](docs/quickstart.md#use-the-current-source) covers the Spring Boot and React builds and the updated playground behavior before those fixes ship in a new tag.

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/modelhike/modelhike/issues). To work on the compiler:

```sh
git clone https://github.com/modelhike/modelhike.git
cd modelhike
blood check
blood lint modelhike
BLOOD_NO_VERDICT_CACHE=1 blood test
```

Some tests need Node.js 20 or newer. If you change the syntax, update the specification in `dsl/` in the same pull request. [CONTRIBUTING.md](.github/CONTRIBUTING.md) has the details, including how to regenerate embedded files, and the [Blood guide](docs/using-with-blood.md#verification) covers the built-in devtester.

Please report security problems privately, as described in [SECURITY.md](.github/SECURITY.md). Everyone taking part is expected to follow the [Code of Conduct](.github/CODE_OF_CONDUCT.md).

## License

[MIT](LICENSE). Third-party notices are in [CREDITS.md](CREDITS.md).
