# 0001 One package per file format

## Status

Accepted.

## Context

The repository holds code that reads (and later possibly writes) file formats of programs used in teaching. The formats have nothing in common: different vendors, different encodings, different licensing situations, different release cycles.

## Decision

One Dart pub workspace, managed with melos, with one package per file format under `packages/<format>/`. Each package has its own version, README, CHANGELOG, LICENSE, glossary and ADRs, and is released on its own. A package contains only the format: bytes in, an in-memory model out (and back, where writing is supported). It does no file I/O and knows nothing about the programs that use it.

## Consequences

- A consumer depends only on the formats it needs, with their dependencies and their licensing situation, and nothing else.
- A fix in one format releases only that package.
- Shared tooling (lints, scripts, rules) lives once at the root.

## Rejected

- **One package for all formats:** every consumer would pull in every format, its dependencies and its licensing risk, and every change would release all formats together.
- **One repository per format:** tooling, rules and agent setup would be repeated in each repository and drift apart.
