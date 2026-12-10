# Project rules: fileformats

Complements `core.md` and `dart.md` with what applies only to this repository.

## Standalone libraries

The packages stand on their own. Nothing in this repository names or hints at a particular consumer: no application, plugin, project or use case of a consumer appears in code, comments, docs, ADRs, tickets, test data or commit messages. A rule is justified by the file format, by correctness, or by safe handling of untrusted input, never by what some consumer needs. A consumer that needs more filters, interprets or protects the data itself.
## Workspace

One Dart pub workspace at the root, managed with melos. One package per file format under `packages/<format>/`, each with its own README, CHANGELOG, LICENSE, GLOSSARY.md, `docs/adr/` and version (semantic versioning). A change to one package touches no other package unless the work package says so.

Rules that apply to only one package go into `.claude/rules/<format>.md` with `paths: packages/<format>/**`.

## License

MIT. Every dependency, including indirect ones, needs a license that allows distributing the package under MIT: permissive (MIT, BSD, Apache 2.0) or MPL 2.0 when included unchanged, with a pointer to its source. No code from GPL projects, not even translated; a GPL project may be read as a source of facts about a format, never of code.

## Test data

Test files contain only invented names (Erika Mustermann) and no data from real people.

## Delegation

`simple-implementer` (Haiku) takes a work package only when it is fully specified (every place and target named, nothing left to choose) and does not touch code that decodes, decrypts, decompresses, parses or validates file content: that code handles untrusted input and goes to `implementer`.
