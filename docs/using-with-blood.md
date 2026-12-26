# Using modelhike with Blood

This guide collects the Blood-specific package setup, API quick-start examples, verification workflow, and embedding regeneration commands for `modelhike`. For the conceptual package overview and subsystem documentation, start with the [README](../README.md).

---

## Installation

Add the package with Blood:

```sh
blood pkg add github:modelhike/modelhike@v0.1.0 --caps=Env,Fs,Process --allow-ffi --allow-callback pg_api_version --allow-callback pg_run
```

Or declare it directly in `package.blood`:

```blood
Package {
    name: "my_app"
    deps: [
        Dep { name: "modelhike", source: .Git { url: "https://github.com/modelhike/modelhike.git", tag: "v0.1.0" }, caps: [.Env, .Fs, .Process], allow_ffi: true, allow_callbacks: ["pg_api_version", "pg_run"] }
    ]
}
```

Then run `blood pkg lock`. `modelhike` itself depends on `regex_builder` (`github:modelhike/regex_builder@v0.1.0`) plus Blood's first-party `verify` and `decimal` packages.

The package name is `modelhike`, version `0.1.0`, entry `modelhike.main`, and its FFI export pattern is `pg_*` for the playground ABI. Blood treats those exported playground entry points as callbacks, so direct consumers must explicitly approve `allow_ffi` and the two callback names shown above. Blood also requires explicit `.Env`, `.Fs`, and `.Process` capabilities because the package boundary includes environment, host-filesystem, and conformance-process operations; pure parsing/rendering/lowering APIs still do not perform ambient effects.

---

## Quick Start

### Parse, hydrate, process annotations, and validate

This inline snippet shows the requester entity from the devtester’s [HelpDesk model](../devtester/examples/helpdesk.modelhike). The full example includes tickets, API declarations, and a lifecycle.

```blood
let input = InlineModelLoader.single(
    "helpdesk.modelhike",
    "===\nHelpDesk\n====\n+ Support\n\n=== Support ===\n\nRequester\n=========\n** id: ID\n* email: String\n"
).load()

let ms0 = ModelFileParser.parse_loaded(input.clone())
let ms1 = HydrateModelsPass.hydrate(move ms0)
let ms = PassDownAndProcessAnnotationsPass.run(move ms1)
let diagnostics = ValidateModelsPass.validate(ms, move input)

assert diagnostics.len() == 0
assert ms.containers.len() == 1
assert ms.modules.len() == 1
```

For host input, `InputResolver.load_file_or_directory(path)` accepts either one `.modelhike` file or a directory. A directory loads every non-`common.modelhike` `.modelhike` file in deterministic filename order, plus adjacent `common.modelhike` and `main.tconfig` support files when present. Single-file input also discovers those support files beside the file.

### Render an inline blueprint

```blood
let snapshot = InlineBlueprintSnapshot.new("quick")
snapshot.add_file("", "main.ss", "render-file \"entity\" as \"out.txt\"")
snapshot.add_file("", "entity.teso", "{{ @container.name }}\n")

let plan = GenerateCodePass.render_inline(ms, ContainerId.new(0), snapshot)
assert plan.diagnostics.len() == 0
assert plan.artifacts.len() == 1
```

For a blueprint bundle, use `GenerateCodePass.render_container(ms, container_id, bundle)`. The render phase seeds either `@container` or `@composite-container`, evaluates blueprint front matter, executes `main.ss`, records artifacts in memory, sorts paths deterministically, and prefixes normal container output with `GenerateCodePass.output_folder_suffix(container)`.

Persisting is an explicit host operation:

```blood
let publisher = Publisher.new("out", true)
let _ = publisher.publish(plan)?
```

`dry_run: true` validates artifact paths without writing. A real publish is atomic per file and rolls back files written by the invocation when a later write fails.

### Lower and verify behavior

```blood
let loaded = InlineModelLoader.single("leave.modelhike", CoreDevTester.leave_workflow_text()).load()
let ms = HydrateModelsPass.hydrate(ModelFileParser.parse_loaded(loaded.clone()))
let ir = SemanticLowerer.lower(ms, move loaded)

let profile = FiniteProfile {
    max_states: 100,
    max_depth: 20,
    domain_bounds: Vec.new<DomainBound>(),
    roles: ["employee", "manager"].to_vec(),
    profile_id: "leave-finite-v1",
}
let result = BfsExplorer.explore(ir, profile)

assert result.exhausted
assert result.violation_id.is_empty()
```

`IrVerifyModel` additionally adapts the same IR/profile pair to Blood's `verify` package for independent proof exploration; `BfsExplorer` provides the direct deterministic breadth-first cross-check. State and edge counts must agree exactly on exhaustive models — and both explorers must fail with matching counterexample traces on mutant models.

The same IR also lowers into a compilable, deterministic Blood reference implementation:

```blood
let reference = RefEmitter.emit(ir, "leaveref")
// reference.blood_source is a standalone Blood module:
// typed leaverefState, leaveref_initial(), leaveref_step(), invariant checks,
// digest header comments, and a line-level source map back to .modelhike spans.
assert reference.source_digest.len() == 64
```

See [semantics and verification](semantics-and-verification.md) for the full artifact-family architecture, exact emission boundaries, and current implementation status.

---

## Verification

Run package checks from this package directory:

```sh
blood check
blood lint modelhike
BLOOD_NO_VERDICT_CACHE=1 blood test
```

`BLOOD_NO_VERDICT_CACHE=1` disables cached verification verdicts so proof-backed tests execute their current inputs.

The package entry is the core devtester. Build and run it with:

```sh
blood build modelhike.main -o /tmp/modelhike-devtester
/tmp/modelhike-devtester
/tmp/modelhike-devtester --input path/to/input.modelhike
```

The devtester executes the standard parse → hydrate → annotations → validate smoke path and then lowers and verifies its built-in leave workflow.

After editing any canonical file in `dsl/`, regenerate the embedded copy from the `modelhike` package directory with:

```sh
blood run modelhike.embedding.main
```

Do not hand-edit `src/embedding/dsl_embedded.blood` or `src/embedding/dsl_embedded_tests.blood`; both are generated from the DSL specifications by `tools/embed_dsl.blood`.
