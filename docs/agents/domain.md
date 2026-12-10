# Domain Docs

How the engineering skills should consume this repo's domain documentation when exploring the codebase.

## Before exploring, read these

- **`GLOSSARY-MAP.md`** at the repo root: it points at one `GLOSSARY.md` per package. Read each one relevant to the topic.
- **`docs/adr/`**: decisions for the whole repository. Also check `packages/<format>/docs/adr/` for decisions of the package you're about to work in.

If any of these files don't exist, **proceed silently**. Don't flag their absence; don't suggest creating them upfront. The `/domain-modeling` skill (reached via `/grill-with-docs` and `/improve-codebase-architecture`) creates them lazily when terms or decisions actually get resolved.

## File structure

Multi-context repo, one context per file format:

```
/
├── GLOSSARY-MAP.md
├── docs/adr/                          ← repository-wide decisions
└── packages/
    ├── packet_tracer/
    │   ├── GLOSSARY.md
    │   └── docs/adr/                  ← package decisions
    └── <format>/
        ├── GLOSSARY.md
        └── docs/adr/
```

## ADR form

One file per decision, `NNNN-<slug>.md`, numbered per directory from `0001`. Sections: **Status**, **Context**, **Decision**, **Consequences**, **Rejected** (each rejected option with its reason). Current state only, no history.

## Use the glossary's vocabulary

When your output names a domain concept (in an issue title, a refactor proposal, a hypothesis, a test name), use the term as defined in the package's `GLOSSARY.md`. Don't drift to synonyms the glossary explicitly avoids.

If the concept you need isn't in the glossary yet, that's a signal: either you're inventing language the project doesn't use (reconsider) or there's a real gap (note it for `/domain-modeling`).

## Flag ADR conflicts

If your output contradicts an existing ADR, surface it explicitly rather than silently overriding:

> _Contradicts ADR-0007 (event-sourced orders), but worth reopening because…_
