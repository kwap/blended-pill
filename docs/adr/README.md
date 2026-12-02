# Architecture decision records

One file per decision, numbered in order: `NNNN-short-title.md`. An ADR
records a decision and why it was taken. It is not rewritten later: to
change a decision, write a new ADR that supersedes the old one, and mark
the old one "Superseded by NNNN".

| ADR | Title | Status |
| --- | --- | --- |
| 0001 | Menu bar blackout strategy | Proposed, on the `spike/feasibility` branch until the spike is finished |
| [0002](0002-generated-project-and-identity.md) | Generated Xcode project and one identity file | Accepted |
| [0003](0003-package-modules.md) | IsletKit modules and dependency graph | Accepted |
| [0004](0004-quality-gates.md) | Quality gates: lint, format, warnings, private API scan | Accepted |
| [0005](0005-sandbox-signing-privacy.md) | Sandbox, entitlements, signing and privacy manifest | Accepted |
| [0006](0006-license-and-cla.md) | GPL-3.0-only with a contributor license agreement | Accepted |

Template:

```markdown
# ADR NNNN: Title

Status: Proposed | Accepted | Superseded by NNNN (YYYY-MM-DD)

## Context
What forces the decision. Facts, constraints, evidence.

## Decision
What we do. Concrete enough to check in a review.

## Consequences
What gets easier, what gets harder, what to watch.
```
