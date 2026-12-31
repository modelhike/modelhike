# modelhike package layout

This file maps the package directories, generated files, and module responsibilities for `modelhike`.

```text
modelhike/
├── package.blood
├── AGENTS.md
├── README.md
├── .github/
│   └── assets/                  # README logos (light and dark)
├── .repo/
├── docs/
│   ├── architecture.md
│   ├── modelling-and-dsl.md
│   ├── pipeline-and-diagnostics.md
│   ├── quickstart.md
│   ├── scripting-and-templates.md
│   ├── semantics-and-verification.md
│   └── using-with-blood.md
├── dsl/
│   ├── README.md                # language index
│   ├── agent.dsl.md
│   ├── attached-sections.dsl.md
│   ├── codelogic.dsl.md
│   ├── config.dsl.md
│   ├── detailed-examples.md     # worked examples; not normative
│   ├── flow.dsl.md
│   ├── hierarchy.dsl.md
│   ├── modelHike.dsl.md
│   ├── printable.dsl.md
│   ├── rules.dsl.md
│   ├── templatesoup.dsl.md
│   └── uiview.dsl.md
├── src/
│   ├── embedding/
│   │   ├── dsl_embedded.blood       # GENERATED — embedded DslSchema markdown
│   │   ├── dsl_embedded_tests.blood # GENERATED — digest and length pins
│   │   ├── verify_embedded.blood    # GENERATED — embedded verification fixture texts
│   │   └── verify_embedded_tests.blood # GENERATED — digest and length pins
│   ├── foundation/
│   │   ├── asset.blood
│   │   ├── canonical_json.blood
│   │   ├── common_regex.blood
│   │   ├── diagnostic.blood
│   │   ├── digest.blood
│   │   ├── pluralizer.blood
│   │   ├── regex_util.blood
│   │   ├── source_span.blood
│   │   └── text_util.blood
│   ├── modelling/
│   │   ├── loader / parser / model-space files
│   │   ├── architecture, domain, API, annotation, and code-logic files
│   │   └── flow, rules, config, printable, UI view, hierarchy, and agent files
│   ├── scripting/
│   │   ├── blueprint.blood
│   │   ├── context.blood
│   │   ├── expr.blood
│   │   ├── front_matter.blood
│   │   ├── lang_libs.blood
│   │   ├── modifiers.blood
│   │   ├── operators.blood
│   │   ├── stmts.blood
│   │   ├── template_soup.blood
│   │   ├── value.blood
│   │   └── wrappers.blood
│   ├── pipeline/
│   │   ├── config.blood
│   │   ├── debug.blood
│   │   ├── hydrate.blood
│   │   ├── persist.blood
│   │   ├── render.blood
│   │   ├── strict_publish.blood
│   │   └── validate.blood
│   └── semantics/
│       ├── ir.blood / lower.blood / interpreter.blood / verifier.blood
│       ├── ref_emitter.blood / behavioral_diff.blood / conformance.blood / monitor.blood
│       └── docs_gen.blood / evidence.blood / cache.blood / orchestration.blood
├── tests/
│   ├── verifier_tests.blood / conformance_tests.blood / ref_emitter_tests.blood
│   ├── monitor_tests.blood / behavioral_diff_tests.blood / docs_gen_tests.blood
│   ├── regex_golden_tests.blood / devtester_tests.blood / model_file_fixture_tests.blood
│   ├── refactor_regression_tests.blood / refactor_property_tests.blood
│   └── fixtures/
│       ├── react/
│       ├── verify/
│       ├── regex_golden/
│       ├── refactor_corpus/
│       └── README.md
├── devtester/
│   ├── dev_main.blood
│   └── examples/helpdesk.modelhike
└── tools/
    └── embed_dsl.blood          # regenerates DSL and verification fixture embeddings
```

The exact directory listings include focused `*_tests.blood` files beside the implementation files they exercise; integration tests live under `tests/`.
