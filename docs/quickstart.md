# ModelHike Quickstart

> **Own the WHAT. Automate the HOW.**

ModelHike compiles a **Source Model**, a short `.modelhike` text file, into real source code through **blueprints** for specific frameworks. This guide takes you from nothing to generated code. Then it shows how to switch stacks, explore behavior, work with an AI agent, and embed the compiler.

Think of it as a trail map: short stops, each with the output you should see.

- [1. Prerequisites](#1-prerequisites)
- [2. Build the CLI](#2-build-the-cli)
- [3. Write your first model](#3-write-your-first-model)
- [4. Validate and fix](#4-validate-and-fix)
- [5. Inspect before you generate](#5-inspect-before-you-generate)
- [6. Preview and generate](#6-preview-and-generate)
- [7. Change the target stack](#7-change-the-target-stack)
- [8. Explore behavior in the playground](#8-explore-behavior-in-the-playground)
- [9. Bring in an AI agent](#9-bring-in-an-ai-agent)
- [10. Use ModelHike as a library](#10-use-modelhike-as-a-library)
- [11. Work on the compiler](#11-work-on-the-compiler)
- [Where next](#where-next)

---

## 1. Prerequisites

| You want to… | You need |
|:--|:--|
| Run the `modelhike` CLI or use the library | Blood (pinned by the package manifest) and Clang 16 or newer, on macOS 15+ (Apple silicon) or Linux (x86-64-v3 or arm64) |
| Build the generated NestJS project | Node.js 20.14 or newer. Running the API also needs MongoDB. |

Install Blood with the [official installer](https://github.com/anomalyco/blood):

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
export PATH="$HOME/.blood/bin:$PATH"
blood --version
```

The package manifest pins the exact compiler; Blood selects it automatically and downloads it on first use.

---

## 2. Build the CLI

The `modelhike` command lives in the [modelhike-cli](https://github.com/modelhike/modelhike-cli) repository. Blood fetches this compiler and the [official blueprints](https://github.com/modelhike/modelhike-blueprints) for you.

```sh
git clone --branch v0.1.0 https://github.com/modelhike/modelhike-cli.git
cd modelhike-cli
mkdir -p bin
blood build modelhike_cli.main -o bin/modelhike
bin/modelhike --help
```

Keep `--branch v0.1.0`. The `main` branch can be ahead of the released packages it depends on, and then it won't build on its own.

The rest of this guide runs from the `modelhike-cli` folder.

---

## 3. Write your first model

Save this as `flights.modelhike`:

```text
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
|:--|:--|
| `===` … `====` | Fences around the container, here `APIs`. `=== Flight Module ====` starts a module. |
| `+ Flight Module` | Adds the module to the container. |
| `#blueprint(...)` | Picks the generation target. |
| `**` / `*` / `-` | Identity / required / optional property. |
| `Reference@Station` | A typed reference to another entity. |
| `@ apis::` | Standard operations: `create`, `get-by-id`, `list`, `update`, `delete`. |
| `## list by …` | A filtered list query. |

`Station` has no `# APIs` section, so it gets the full set of standard operations. Add `@ apis:: none` to an entity to turn them off.

The full syntax is in the [language index](../dsl/README.md) and the [core language specification](../dsl/modelHike.dsl.md).

---

## 4. Validate and fix

```sh
bin/modelhike validate --input flights.modelhike
```

```text
Valid: yes
Diagnostics: 0
Errors: 0
Warnings: 0
```

Now break it on purpose. Change `- aslot : String` to `- aslot : Statoin` and validate again:

```text
Valid: no
Diagnostics: 1
Errors: 0
Warnings: 1

- WARN [W301] Type 'Statoin' referenced by property 'aslot' in 'Flight' not found. (flights.modelhike:12)
```

This diagnostic includes a source location and a stable code. Add `--format json` to see suggestions when available, such as "did you mean 'Station'?".

`fix` applies those suggestions and prints the corrected model. It doesn't change your file:

```sh
bin/modelhike fix --input flights.modelhike
```

```text
Fixed: yes
Applied fixes: 1
  - [W301] Replaced 'Statoin' with 'Station' (line 12)
```

A suggestion is only the closest match. Here `Station` is a real type, but the property was meant to be a `String`, so change it back to `String` before you move on.

| Exit code | Meaning |
|:--|:--|
| `0` | Success |
| `1` | Warnings, or a check that did not pass |
| `2` | Errors |
| `3` | The input could not be read or parsed |
| `4` | Generation failed |
| `64` | The command was used incorrectly |

What each diagnostic means is in the [diagnostic code catalog](pipeline-and-diagnostics.md#diagnostic-code-catalog).

---

## 5. Inspect before you generate

```sh
bin/modelhike explain --input flights.modelhike           # containers, modules, entities, API counts
bin/modelhike inspect Flight --input flights.modelhike    # one entity: properties and APIs
bin/modelhike list-types --input flights.modelhike        # every declared type
bin/modelhike preflight --input flights.modelhike         # is this model ready to generate?
```

Before you rename or remove something, ask what depends on it:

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

Breaking changes if Station is modified:
  - Rename 'Station' to 'Airport' in property arrival Station constraint target of 'Flight' (currently 'Station')
  - Rename 'Station' to 'Airport' in property arrival Station of 'Flight' (currently 'Ref@Station')
```

---

## 6. Preview and generate

```sh
# Preview: prints the file tree and writes nothing
bin/modelhike dry-run --input flights.modelhike --container APIs

# Write the files
bin/modelhike generate --input flights.modelhike --container APIs --output ./generated
```

This model produces a Spring Boot project of 39 files in `./generated/APIs`:

- **For each entity:** a model class, an input type, a repository, a controller, a class for each operation, and an `Apis.http` file of sample requests.
- **For the project:** a GraphQL schema, a Gradle build, Docker files, and a PlantUML class diagram.

Without `--output`, files go to `modelhike-output` in the folder you run the command from.

> **Known issue in v0.1.0:** this Spring Boot project does not compile as generated. To get a project that compiles today, use the NestJS blueprint in [step 7](#7-change-the-target-stack). See [known issues](../README.md#known-issues) for the causes.

The output is ordinary source code that you can read, test, and change. Generating again can overwrite direct edits, so put recurring changes in the model or the blueprint.

> **Before you deploy:** generated projects are starting points. The NestJS scaffold does not enforce authentication or authorization, and Spring Boot emits stubs for custom-logic operations. Review validation, secrets, CORS, network exposure, and database settings first. See the [blueprint security notes](https://github.com/modelhike/modelhike-blueprints/blob/main/README.md#generated-application-security-posture).

---

## 7. Change the target stack

There are four official blueprints. `bin/modelhike list-blueprints` prints them.

| Blueprint | Output | Files from this model |
|:--|:--|--:|
| `api-springboot-monorepo` | Spring Boot + Java: GraphQL, reactive WebFlux, MongoDB | 39 |
| `api-nestjs-monorepo` | NestJS + TypeScript: REST, CQRS, MongoDB, Yup validation, Jest | 54 |
| `web-react-app` | Vite + React + TypeScript: typed models, mock data, views | 12 |
| `playground-mock-backend-js` | Plain JavaScript: portable mock backend, in-memory store, simulated HTTP, rules, flows, and coverage | 5 |

Edit the `#blueprint(...)` tag, or override it from the command line. An override also needs `--container`:

```sh
bin/modelhike generate --input flights.modelhike --blueprint api-nestjs-monorepo --container APIs --output ./generated-nest
```

To build the NestJS scaffold and run its tests, use a subshell so you stay in the CLI directory for the rest of this guide:

```sh
(
  cd generated-nest/APIs &&
  npm install --ignore-scripts --legacy-peer-deps &&
  npm run build &&
  npm test -- --coverage=false
)
```

All 16 generated tests pass with coverage disabled. The default test command still fails the generated coverage thresholds. The React target fails its type check for this model because `Flight` has a `Reference` property; see [known issues](../README.md#known-issues).

Blueprints differ in what they support. Both API blueprints support `## list by`, for example, but only Spring Boot accepts custom-logic operations. The [blueprint catalog](https://github.com/modelhike/modelhike-blueprints/blob/main/docs/blueprints-catalog.md) has the details.

### Models with more than one file

Point `--input` at a folder to load every `.modelhike` file directly inside it. Subfolders are not searched. Two optional files have special roles:

- **`common.modelhike`** holds types that all your models share, such as an `Audit` block. `Reference`, `ExtendedReference`, and `CodedValue` are built in, so define them only if you want to change them.
- **`main.tconfig`** holds settings for the blueprint, one `key : value` per line, such as `Product-name`, `company-pkg-prefix`, or `db-uri`.

The [shop example](https://github.com/modelhike/modelhike-cli/tree/main/examples/shop) uses both.

### Your own blueprints

Pass `--blueprints <folder>` or set `MODELHIKE_BLUEPRINTS`. The folder holds one subfolder per blueprint, each with a `main.ss`. Start with the [template specification](../dsl/templatesoup.dsl.md) and the [authoring guide](https://github.com/modelhike/modelhike-blueprints/blob/main/docs/authoring-and-embedding.md).

---

## 8. Explore behavior in the playground

A model can also say what is allowed to happen, and who may do it:

```text
===
Billing App
====
+ Billing

=== Billing ===

Subscription
============
** id: ID
* plan: String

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

Start the playground. It opens `http://127.0.0.1:4801` in your browser, runs on your machine, and works offline:

```sh
bin/modelhike wasm-playground
```

Paste the model into the editor, then try the modes:

| Mode | What to try |
|:--|:--|
| **Verify** | Explores every state it can reach and draws the graph. This model has 4 states and 4 transitions, and every state is reachable. |
| **Simulate** | Fire events one at a time. Try `activate`, then `paymentFailed`, then `cancel`. |
| **Model** | Shows the parsed model and its diagnostics. |
| **Spec & Code** | Generates business documentation from the model. |

That last event is rejected:

```text
transition 'cancel' requires state 'ACTIVE', current state is 'PAST_DUE'
```

So this model does not let a customer with a failed payment cancel. If that isn't what you want, you have found the problem before writing any code. To allow it, add a transition with its own name:

```text
\__ PAST_DUE -> CANCELLED : cancelPastDue [customer]
```

Give each transition in a flow a different event name. Two transitions that share one are not handled correctly in this release.

Use `--port <port>` for a different port, or `--no-open` to stop it from opening a browser. [Semantics and verification](semantics-and-verification.md) explains what is checked and where the limits are.

---

## 9. Bring in an AI agent

An agent can draft and refine the model, but it never decides what the compiler generates. It uses the same commands as you do. Nothing prompts for input, `--input -` reads a model from stdin, and `--format json` returns structured results.

```sh
# Give the agent the language specification
bin/modelhike dsl-schema-in-markdown

# Check a draft without saving it
cat flights.modelhike | bin/modelhike validate --input - --format json
```

A loop that works well:

1. The agent reads the language specification and drafts a model.
2. It runs `validate`, then `fix` or edits the model until the diagnostics are clear.
3. It runs `explain` and `dry-run` to show you what would be generated.
4. You review the model and approve `generate`.

This release has no MCP server; agents can use the CLI directly. The [v0.1.0 CLI reference](https://github.com/modelhike/modelhike-cli/blob/v0.1.0/docs/cli-reference.md) covers all 14 commands.

---

## 10. Use ModelHike as a library

Add the compiler to a Blood package:

```sh
blood pkg add github:modelhike/modelhike@v0.1.0 \
  --caps=Env,Fs,Process --allow-ffi
blood pkg lock
```

The flags approve the environment, file, and process access the package can use, plus its host FFI boundary. The full playground WASM ABI is exported by `modelhike-blueprints`. The [README](../README.md#use-it-as-a-library) has a complete program to start from, and [Using modelhike with Blood](using-with-blood.md) covers rendering, publishing, and verification.

---

## 11. Work on the compiler

```sh
git clone https://github.com/modelhike/modelhike.git
cd modelhike
blood check
BLOOD_NO_VERDICT_CACHE=1 blood test
```

The built-in devtester parses and validates a model, then verifies a sample workflow:

```sh
blood build modelhike.main -o /tmp/modelhike-devtester
/tmp/modelhike-devtester
/tmp/modelhike-devtester --input path/to/input.modelhike
```

To try a blueprint against a model, use `bin/modelhike devtester` from the CLI. Before you open a pull request, read [CONTRIBUTING.md](../.github/CONTRIBUTING.md).

---

## Where next

- **The language:** [index](../dsl/README.md), [core specification](../dsl/modelHike.dsl.md), and [worked examples](../dsl/detailed-examples.md)
- **Blueprints and templates:** [scripting guide](scripting-and-templates.md) and [template specification](../dsl/templatesoup.dsl.md)
- **The ideas behind it:** [modelhike.com](https://modelhike.com/) and the [FAQ](https://modelhike.com/faq.html), including when ModelHike is a poor fit
- **Questions and bugs:** [GitHub Issues](https://github.com/modelhike/modelhike/issues)

See you on the trail.
