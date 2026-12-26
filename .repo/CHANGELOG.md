# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses semantic versioning while it remains in the `0.x` series.

## [Unreleased]

### Changed

- Suggestion distances use `std.text.damerau_levenshtein`: adjacent transpositions count as one edit (so a swapped pair in a typo ranks higher), and distances are byte-based rather than Unicode-scalar-based.
- `urlEncode` and `urlDecode` use `std.enc`: `-`, `_`, `.` and `~` are no longer percent-escaped, and invalid UTF-8 percent escapes decode to U+FFFD instead of returning the input undecoded.
- `JsonValue.encode_pretty` uses `std.json.format_pretty`: `"key": value` layout, `[]`/`{}` for empty collections, and `/` is not escaped. Keys stay sorted.
- Monitor checkpoints decode with `std.json`: a field of the wrong type now restores a fresh monitor instead of silently dropping that field.

### Fixed

- `fill-and-copy-file` without a `to` target now copies the filled file under its own name, as `copy-file` does, instead of failing to match and aborting the render.

### Removed

- Removed unused public helpers: eleven dead `ModelRegex` pattern constructors, `CommonRegex.whitespace1`, `TemplateValue.is_nullish`, `ModifierKind.is_known`, `JsonEncoding.escape_text`, `EvidenceSchema.status_valid`, `CoverageRecord.from_ir_item`, `Expr.canonical_string`, and the unused `TemplateScalar` and `FlatLogicLineKind` types. None had callers in any package, test, blueprint, or documentation.

## [0.1.0] - 2026-01-01

### Added

- Initial open-source release.
