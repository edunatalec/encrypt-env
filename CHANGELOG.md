# Changelog

## [4.3.0] - 2026-12-18

### Added

- `gen --no-doc-values` keeps every value out of the generated files and out of the terminal. The getter docs, the `toMap` doc and the comments inside `toMap` show `<redacted>`, the configuration summary the command prints shows the keys with `<redacted>` values, and the generated test checks each getter's type, plus that a non-empty string is still non-empty, instead of comparing it with the value. The default is unchanged: the values stay in the docs, where hovering a getter shows them. The comments never reach the compiled app, but any tool that reads the source does, an AI coding agent included, and it sends what it reads to a model. In `--encrypt` mode the generated test still embeds the AES-256 key; add `--no-test` to keep it out too.

### Fixed

- A list value in the configuration now stops `gen` with an error that names the key, and no file is written. It used to finish with success and generate a `YamlList` getter (`List<dynamic>` from JSON) that called a `parse` that does not exist, so the app that imported the file did not compile.
- A top-level key that is not a map (a single value or a list) now stops `gen` with an error that names the key. It used to fail with a raw type-cast message that named nothing.
- An AES key that is not valid base64 now exits with the usage code (64) and an "Invalid AES-256 key" message. It used to exit with the I/O code (74), because the key error `fortis` throws was not the one the command caught.

## [4.2.0] - 2026-09-16

### Fixed

- The generated Dart file now opens with `// dart format off`, so a project that formats its own sources leaves it alone. Without the directive `dart format` rewrote the file it had just generated — tabs became spaces and every hex byte of the encoded payload moved to its own line, taking one vaulto environment from 826 lines to 8,950.

### Changed

- SDK floor raised from `^3.8.0` to `^3.12.0`. `cli_completion` and `pub_updater` both require Dart 3.12 as of their 0.6.0 releases, and staying on 0.5.x meant shipping a CLI whose shell completion and self-update were a major behind. Dart 3.8 through 3.11 no longer resolve.

## [4.1.0] - 2026-08-01

### Added

- `CONTRIBUTING.md` now ships in the published archive, which is what makes pub.dev show the "Contributing" link in the package sidebar.

### Changed

- SDK floor raised from `>=3.0.0 <4.0.0` to `^3.8.0`. The old range was never installable below 3.8: no `fortis ^0.3.0` release supports an older SDK, so `dart pub global activate encrypt_env` failed at resolution for part of the range it claimed to support
- API reference: symbols cited in prose are now links, and the library doc states what the tool generates instead of only pointing at the README.
- README follows the skeleton shared by the published packages: `## Contents` lists only top-level sections and only what comes after it, `## Why encrypt_env` states the case for the tool, and `## Example` points at the config templates.
- README gained a `## Contributing` section, and links to repository files are now absolute. A relative link is rewritten to GitHub on the package page but left untouched in the generated API reference, where it resolved to a 404.
- The multilingual guides moved from `docs/` to `guides/`, so the README links point there now. A published package does not carry `docs/`, and the folder sat one letter away from dartdoc's `doc/`, which holds the category pages.

## [4.0.1] - 2026-07-28

### Changed

- Configuration errors are now thrown as `FormatException` instead of bare strings — same messages, easier to catch programmatically.
- Adopted the stricter shared analysis options (strict casts, plus async, import, immutability and bug-prone lints); source and tests adjusted to the new rules — no behavior change.

## [4.0.0] - 2026-05-04

### Added

- `toScreamingSnakeCase()` extension on `String` (in `lib/src/utils/string_utils.dart`), companion to `toSnakeCase()`. Splits on `_`, `-`, whitespace, and camelCase/PascalCase boundaries (acronyms included), then joins with `_` and uppercases everything

### Changed

- **BREAKING:** Nested maps in the config now generate dedicated typed classes instead of `Map<String, dynamic>` getters. A YAML section like `database.credentials.username` now exposes `Database.credentials.username` (typed), `Database.credentials.toMap()`, and `Database.toMap()`. Recursive — works for any depth. Migration: replace map-style access (`Database.credentials['username']`) with property access (`Database.credentials.username`)
- Every generated class now exposes a `toMap()` method (top-level via `static`, nested via instance). Map keys are still encoded by the active strategy and decoded at call time, matching the previous obfuscation guarantees
- `toSnakeCase()` is now canonical: returns the entire string lowercased (`'helloWorld'.toSnakeCase()` → `'hello_world'`, was `'hello_World'`). Whitespace is also treated as a separator alongside `_` and `-`. Code generators (`CodeBuilder`, `TestBuilder`) drop the redundant `.toSnakeCase().toLowerCase()` / `.toSnakeCase().toUpperCase()` chains in favor of the canonical helpers

### Fixed

- Generated file no longer fails to compile when sibling sub-maps share keys (e.g. `firebase.android.api_key` and `firebase.ios.api_key`). Previously, `_buildMapGetter` emitted private getters into the parent class scope, producing `'_apiKey' is already defined` for any pair of sibling maps with overlapping keys. Each sub-map now lives in its own class scope, eliminating the collision
- `toPascalCase` / `toCamelCase` now preserve camelCase boundaries when the input itself is camelCase or PascalCase. Previously, `'minConnections'.toCamelCase()` collapsed to `'minconnections'` because the implementation lowercased the input before splitting on `_-`, destroying word boundaries. Acronym blocks (`'IDLE_timeout'` → `'idleTimeout'`, `'HTTPServer'` → `'httpServer'`) and chaotic mixes (`'mixed_camelCase-stuff'` → `'mixedCamelCaseStuff'`) are now handled. Whitespace is also treated as a separator alongside `_` and `-`

## [3.3.0] - 2026-04-25

### Changed

- Bumped `fortis` dependency to `^0.3.0` (was `^0.2.0`). Projects consuming AES-encrypted output must update their own `fortis` constraint to match
- Generator no longer runs `dart format` on the main output file. The file is written as emitted by `CodeBuilder` (tab-indented, with hex literals kept on single lines), preserving a dense and predictable fingerprint. The accompanying test file is still formatted
- Generated `_decode` / `_seed` / `_perm` footer (XOR mode) now uses explicit types (`int s`, `final List<int> p`) and blank lines between setup and `return`, matching the package's internal code style

### Fixed

- Generated file no longer fails to compile when the config has nested maps with 2+ levels of depth. `_buildMapGetter` was double-prefixing inner-map value getters (`__host` instead of `_host`), producing `Undefined name '__host'` errors at compile time
- README links under "Documentation" pointed to the old `doc/` directory; they now resolve correctly after the rename to `docs/`

## [3.2.0] - 2026-04-16

### Added

- Warning when generating AES test files alerting that the embedded key must not be committed to public repositories
- Dartdoc on the library directive (resolves pub.dev `Documentation` scoring)

### Changed

- `AesStrategy` uses the typed `Fortis.aes().gcm().cipher(...)` shortcut; `_cipher` is now declared as `AesAuthCipher` (the statically-typed AEAD variant from fortis 0.2.0)
- Generator runs `dart format` on the main output file too — previously only the test file was formatted
- `Random.secure()` is reused across encoding operations instead of being re-instantiated per value
- Command error handlers now log stack traces via `_logger.detail(...)` — visible under `--verbose`
- `GenerateCommand` catches `FortisConfigException` separately, returning `ExitCode.usage` (64) with a clearer message for invalid AES keys

### Fixed

- `toSnakeCase()` now inserts `_` between camelCase/PascalCase boundaries. YAML keys like `helloWorld` produce `hello_world` (with `-s sc`) or `HELLO_WORLD` (with `-s ssc`), instead of the previous `helloworld`/`HELLOWORLD`
- Test generator now escapes `$`, `\`, `'`, `\n`, `\r`, `\t` in string values — values like `password$123` no longer produce a test file that fails to compile
- `CodeBuilder` rejects `null` config values with `FormatException` naming the offending key, instead of generating invalid Dart (`static Null get ...`)
- `Map.merge` detects base/override type mismatches (e.g. primitive vs map) and raises `FormatException` with context, instead of an opaque `TypeError`

## [3.1.0] - 2026-04-13

### Added

- Support for `.yml` and `.json` config file formats in addition to `.yaml`
- Auto-detection of config file format with priority order: `.yaml` > `.yml` > `.json`
- Base and environment-specific files can use different formats (e.g., base in `.yaml`, env override in `.json`)
- Interactive prompt to enable/disable test file generation (`Generate test file?`)
- Configuration examples in `example/README.md` with ready-to-use YAML and JSON templates

### Changed

- Reordered interactive CLI flow: mode and style first, then config input, then output options
- Improved interactive prompts with clearer descriptions (e.g., `Config file name (without extension):`, `Output file name (without .dart):`)
- `ConfigReader` now probes for supported extensions instead of hardcoding `.yaml`
- Error messages list all tried file paths when no config file is found
- Updated CLI description and README to reflect multi-format support

## [3.0.0] - 2026-04-12

### Added

- Strategy pattern architecture for obfuscation/encryption extensibility
- Multi-layer XOR obfuscation: per-value salt, byte shuffle, derived key XOR
- AES-256-GCM encryption mode via `--encrypt --key <base64_key>` using [fortis](https://pub.dev/packages/fortis)
- `AesStrategy` for real encryption with runtime key initialization
- `ObfuscationStrategy` abstract interface for obfuscation/encryption extensibility
- `--encrypt` flag and `--key` option in CLI
- `keygen` command to generate random AES-256 keys
- Automatic test file generation (`test/{file}_test.dart`) with `--[no-]test` flag
- Auto-detection of Flutter vs Dart projects and package name via `pubspec.yaml`
- Interactive CLI mode when running `gen` without arguments
- `ConfigReader` for independent YAML configuration loading
- `CodeBuilder` and `TestBuilder` for Dart source code generation
- `bytes_utils.dart` with deterministic PRNG (`seedFromSalt`, `generatePermutation`)
- Documentation in English, Portuguese, and Spanish (`doc/xor-obfuscation/`, `doc/aes-encryption/`)
- Comprehensive test suite rewritten from scratch

### Changed

- Refactored `Generator` into a thin orchestrator delegating to `ConfigReader`, `CodeBuilder`, and `ObfuscationStrategy`
- Replaced single global salt with per-value unique salts (32-64 bytes each)
- Salt is now fragmented into two parts in the generated file
- Renamed `encrypt_utils.dart` to `bytes_utils.dart`
- Generated decode function now uses `String.fromCharCodes` instead of `Utf8Decoder`
- Generated file no longer requires `dart:convert` import

### Removed

- Old single-pass XOR obfuscation (`stringToHex`, `_encode`)
- Global `keyBytesSize` getter
- Previous test suite (replaced entirely)

## [2.1.0] - 2026-01-31

### Fixed

- Correct toCamelCase behavior for strings with length <= 2

## [2.0.2] - 2025-09-02

### Changed

- Updated documentation

## [2.0.1] - 2025-09-02

### Changed

- Updated documentation

## [2.0.0] - 2025-09-02

### Added

- Support for primitive types: **int**, **double**, and **bool** in YAML configuration

### Changed

- Updated CLI commands for generating the encrypted file
- Default `case style` changed to **camelCase**
- Generated class is now declared as **sealed**

### Fixed

- Improved error message when YAML configuration is invalid

### Removed

- Removed all `// coverage:ignore-line` directives

## [1.1.2] - 2025-05-19

### Changed

- Updated generator to insert `// coverage:ignore-line` for untestable lines
- Renamed internal files for consistency and clarity
- Updated package dependencies to latest versions

## [1.1.1] - 2025-02-10

### Changed

- Update project

## [1.1.0] - 2024-03-13

### Added

- Package update functionality

### Changed

- Enhance code for improved usability

## [1.0.1] - 2024-03-13

### Changed

- Update README

## [1.0.0] - 2024-03-13

- First release
