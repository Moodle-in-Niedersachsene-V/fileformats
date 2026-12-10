---
paths:
  - "**/*.dart"
  - "**/pubspec.yaml"
  - "**/analysis_options.yaml"
template: rules/dart
template-version: 1588c7d76ac6
---

# Dart

- Follow Effective Dart. Lints from analysis_options.yaml (default: `package:lints/recommended.yaml`). `dart format` and `dart analyze` with zero issues.
- Package structure: the public API is exported from `lib/<package>.dart`, the implementation lives in `lib/src/`; deviations recorded in the package README ("Package structure").
- Package code is pure Dart: no Flutter, no `dart:io`.
- Immutable models; sealed classes and switch expressions for states and results.
- No `!` unless the invariant is local and obvious.
- Every Future is awaited or explicitly `unawaited()`. Cancel subscriptions, close streams.
- Tests with `package:test`; replace dependencies through their interfaces.
