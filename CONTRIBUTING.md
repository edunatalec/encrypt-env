# Contributing

Thanks for taking the time. This document is the contract for whoever writes code here —
the `README.md` is the contract for whoever uses `encrypt_env`.

## Before you open a PR

One command has to be green:

```bash
./scripts/verify.sh
```

It is the same script the release runs, minus tag, push and publish: dependencies, the
generated version file, the README version pin, the CHANGELOG entry, analyze, tests, the
examples inside the `///` docs, `dart doc` with zero warnings, the publish dry-run, and a
pana score of 160/160. If it passes locally it passes in CI, because CI runs that file and
nothing else.

It needs network (it asks pub.dev which pana version to use) and a Dart SDK at or above the
floor declared in `pubspec.yaml`. Running it changes your globally activated pana version —
pub.dev always scores with the newest one, so the script installs exactly that.

`lib/src/version.dart` is generated from the pubspec `version:` by
`scripts/generate_version.sh`. The verify step regenerates it and fails when the result
differs from what is committed, so a version bump and its regenerated file land in the same
commit. Nothing commits it for you.

## What CI checks

Two jobs, both on every pull request:

- **Verify** — `./scripts/verify.sh` on the current stable Dart.
- **Floor** — analyze and test on the **lowest** Dart `encrypt_env` supports, read straight
  from `pubspec.yaml`. This job earns less in a Dart-only package than in a Flutter one: the
  Dart SDK annotates `@Since`, so an API newer than the floor already warns on the top and
  the gate already fails. What is left still matters — APIs that carry no annotation,
  dependency resolution at the floor (`cli_completion` and `pub_updater` are what pin it to
  3.12, and they are the reason the floor is not lower), and runtime behavior. It costs about
  two minutes, so it stays.

## Conventions

- **No `//` comments.** A fact that needs recording goes in the commit message, in this
  document, or in a test. Analyzer directives (`// ignore:`) are not comments and may stay.
- **`///` dartdoc is mandatory on every public member**, in English, with a runnable
  example. `public_member_api_docs` is enforced, and `scripts/verify_doc_examples.sh`
  compiles every ```dart fence found in `lib/`.
- **Generated files pass the lints by content, never by an analyzer exclude.**
  `scripts/generate_version.sh` writes the `///` doc on `packageVersion` itself. pana
  applies the package's own linter rules but discards `analyzer.exclude`, so an exclude
  keeps `dart analyze` quiet while the score drops (that is exactly what happened on 4.0.1).
- **Behavior changes ship with their test.** Bug fixes start red: write the failing test
  first, watch it fail for the right reason, then fix.
- **Tests that generate a test file write relative to the current directory.** The generator
  writes to `test/<out-file>_test.dart` in the working directory, which is the repository
  itself while the suite runs. Any test exercising the `testBuilder != null` branch needs a
  unique `out-file` — derive it from the temp directory name — and an `addTearDown` that
  removes it, or it overwrites a real file in `test/`.
- **Generated-code templates follow the same style as the source.** The string templates in
  `xor_strategy.dart` and `code_builder.dart` obey the package's rules (explicit types,
  blank lines between logical blocks). After changing one, generate a sample and read the
  output.
- **A user-facing change updates the README and the CHANGELOG in the same commit.**
- **Commits are conventional and lowercase**: `feat:`, `fix:`, `chore:`, `docs:`. No body,
  no co-author trailers.

## Deliberate gaps

These are absent by decision, not by omission — a PR adding one will be declined.

- **The generated Dart file is never passed through `dart format`.** It is written exactly
  as `CodeBuilder` emits it: tab-indented, with each hex literal array on a single line.
  That shape is the point — it keeps the output dense and its diff predictable across runs.
  Only the generated test file is formatted.
- **The generated code keeps the plaintext values in `///` comments.** Each getter carries
  its decoded value and each `toMap()` a pretty-printed dump, so the IDE is useful while you
  work. Dart and Flutter strip comments during compilation, so they never reach the shipped
  binary — the bytes that ship are the encoded arrays inside the getter bodies.
- **`example/` holds configuration templates, not a runnable Dart program.** The product is
  a command line; a `dart run example/example.dart` would have nothing to show that
  `encrypt_env --help` does not. pub.dev renders `example/README.md` on the Example tab.

## Releasing

Releases are cut by the maintainer, from `master`, with `./scripts/release.sh`. It refuses
to run outside `master` or with a dirty working tree — `pub publish` packs the files on
disk, not the commit — then runs the full `verify.sh` before tagging. Nothing publishes
from CI. Regenerate and commit `lib/src/version.dart` before running it — the release only
verifies that it is in sync.
