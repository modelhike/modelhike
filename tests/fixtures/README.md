# ModelHike test fixtures

Fixtures live under `tests/fixtures/` so package-owned unit tests and
integration tests can load the same checked-in inputs without monorepo
assumptions.

| Fixture | Exercised by | What it pins |
|---|---|---|
| `verify/leave.modelhike` | `tests/verifier_tests.blood`, `tests/conformance_tests.blood`, `tests/ref_emitter_tests.blood`, `tests/monitor_tests.blood`, `tests/behavioral_diff_tests.blood`, `tests/docs_gen_tests.blood` | Flow lifecycle, role-guarded transitions, dual-explorer finite verification, reference emission, conformance harness generation, behavioral diffing, and monitor replay. |
| `verify/inventory.modelhike` | same integration tests as above | Bounded integer input domain, conditional/constraint rules, reject constraints, exhaustive verification, and mutant witness detection. |
| `verify/order_payment.modelhike` | `tests/verifier_tests.blood`, `tests/conformance_tests.blood`, `tests/monitor_tests.blood` | Multi-state order/payment lifecycle with mixed roles and a rule/constraint pair. |
| `regex_golden/` | `tests/regex_golden_tests.blood` | Byte-for-byte normalized regex behavior over `corpus.txt`, `words.txt`, and expected captures (`expected_*.txt`). |
| `react/` | `tests/model_file_fixture_tests.blood` | Realistic React blueprint model input plus shared common model and `main.tconfig`. |
| `refactor_corpus/` | `tests/refactor_regression_tests.blood`, `tests/refactor_property_tests.blood` | Adversarial and realistic regression corpus described in `refactor_corpus/README.md`. |

Fixtures are test data only; do not place library/public API `.blood` files
under `tests/`, because Blood classifies every `*/tests/*` file as test-only.
