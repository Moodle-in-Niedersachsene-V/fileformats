---
template: rules/core
template-version: 1588c7d76ac6
---

# Project Rules

Copied from the project-rules template. Project-specific rules go into `project.md` next to this file; where the project deviates from a rule in a template module, change or delete it there, never leave both. Do not read the template unless the user asks to sync the project rules.

## Working style

- Ask when something is unclear or contradictory instead of guessing. When proceeding on an assumption, state it.
- Do what was asked. Propose unrequested features, refactorings or dependencies; don't implement them without agreement.
- Git only when the user asks for it; read-only commands (status, diff, log) are fine. Commit messages say what changed and why — git history is where the project's history lives.

## Where information lives

Each piece of information has exactly one home; other places link to it instead of repeating it.

| File | Content |
|---|---|
| README.md (root) | Overview for humans: pitch, list of packages, developer guide for the workspace |
| packages/<format>/README.md | Everything for users of one package: description, usage example, quickstart, guide, package structure |
| docs/adr/ | Decisions for the whole repository, including rejected options, each with its reasons |
| packages/<format>/docs/adr/ | Decisions for one package |
| GLOSSARY-MAP.md, packages/<format>/GLOSSARY.md | Domain language, one glossary per package |
| packages/<format>/CHANGELOG.md | One headline per notable change of that package, grouped by version; no details |
| Code comments | Implementation details: why the code is the way it is, non-obvious constraints, format details, measurements |
| .scratch/ | Open items: specs and tickets |
| CLAUDE.md | Only what an agent needs beyond the above |

- Describe the current state, not how it came about. Keep a past fact only if it prevents a real mistake, and record it as a decision (e.g. a rejected approach that would otherwise be proposed again).
- A change is done when READMEs, ADRs, glossaries, CHANGELOGs and comments match the new state.
- Keep CLAUDE.md short; it is loaded in every session.

## README structure

Each package README:

1. Package name and pitch: what it does and for whom. Subsections: description, license (link to LICENSE), usage example, quickstart.
2. Guide: what users need beyond the quickstart. The API documentation should explain itself; describe what isn't obvious.
3. Developer notes: package structure, links to its GLOSSARY.md, docs/adr/ and CHANGELOG.md.

The root README: pitch, license, list of packages with links, developer guide for the workspace (prerequisites, build, test, repository structure, links to docs/adr/ and GLOSSARY-MAP.md).

## Conventions

- English for docs, code, identifiers, comments and commit messages.
- Markdown: never hard-wrap prose; one paragraph per line. Line breaks only where Markdown syntax requires them.
- Images in docs/images/ of the package they belong to. LICENSE.md (root) and LICENSE (each package) hold the license the developer chose.

## Architecture

- Format logic is independent of infrastructure (files, network): packages work on bytes and in-memory models; reading from and writing to disk is the caller's job.
- The concrete structure is recorded in each package README ("Package structure") and followed.
- No duplicated logic: look for existing code before writing new helpers.
- Simplest design that meets the requirements: no speculative abstractions, options or extension points.

## Code

- Small units with one responsibility; names that make "what" comments unnecessary.
- Comments explain why, never what. No commented-out code. No change notes ("now uses X", "fixed …").
- Handle errors explicitly or let them propagate; never swallow them. Validate external input at the boundary: every file is untrusted input.
- No secrets in code or repository.
- Don't reformat or refactor unrelated code in the same change.

## Tests and verification

- Format logic has tests. Tests check behavior, not implementation details, with deterministic data (fixed ids, dates, seeds).
- Never weaken or delete a test to make it pass; fix the code or ask.
- Before reporting work as done: formatter applied, analyzer clean, tests pass. State plainly what could not be verified.

## Agents

- The main session works with the developer: clarifying, planning, design decisions, review. Planning stays here because subagents can't ask the developer.
- Implementation beyond small edits, as a clearly defined work package (goal, affected files, acceptance criteria) → `implementer`; fully specified mechanical packages → `simple-implementer` (see `project.md`).
- Complex but self-contained investigation (root cause, options, impact) → `analyst`.
- Small changes directly; every delegation starts cold.
- Review delegated results against the plan before reporting them as done.
