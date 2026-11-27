# Horizon engineering

These references describe the backend, API, and operations of the app as
implemented today (the [old version](../README.md)) and deferred work on that
system. Code and configuration are the implementation source of truth. For the
new product direction, see the [vision](../../vision.md).

## Current implementation and operations

| Area | Reference |
| --- | --- |
| Client/backend wire shapes and errors | [API contracts](architecture/api-contracts.md) |
| Backend flow, storage, and failure behavior | [Backend architecture](architecture/backend.md) |
| Generation telemetry and privacy | [Observability](architecture/observability.md) |
| Admin access and console behavior | [Admin dashboard](operations/admin-dashboard.md) |
| Secrets and deployment binding | [Secrets](operations/secrets.md) |
| Release checks and console state | [Release checklist](operations/release-checklist.md) |

## Future engineering work

The [engineering roadmap](planning/roadmap.md) contains deferred technical work,
including the self-hosted places and imagery proposal. It is not an approved
product direction or release commitment. Reassess it against the chosen product
need or measured operational trigger before promoting it to active work.

## Where new information belongs

- Update the architecture or operations reference when implemented behavior
  changes. A product proposal alone does not change the current-system reference.
- Keep deferred technical proposals in the roadmap, with their status explicit.
- Record consequential engineering choices in the relevant reference using the
  format below; link the affected plan and implementation documentation.
- Keep product direction and open product questions in the
  [vision](../../vision.md) and [roadmap](../../roadmap.md).

## Decision records

Record consequential product or engineering choices in the relevant document: why a
direction was selected, which alternatives were considered, and what tradeoffs
were accepted. Keep current behavior in the relevant implementation reference
and future possibilities in product planning or the engineering roadmap.

No standalone decision records have been added yet. Existing architecture
documents still describe the current implementation; their contents have not
been retroactively assigned approval dates or decision history.

### Record format

Add a decision section to the relevant product or engineering document. Use a
unique sequential number within that document and the outline below; adapt
heading levels to fit the containing document.

```markdown
# NNNN: Decision title

Status: proposed | accepted | superseded
Area: product | engineering
Date: YYYY-MM-DD

## Context
What problem requires a choice? Link the relevant evidence and documents.

## Alternatives
What options were considered, and what tradeoffs distinguish them?

## Decision
What is proposed or has been chosen, and why?

## Consequences
What does this enable, cost, or constrain? What remains uncertain?

## Follow-through
Link the affected product plan, implementation reference, or follow-up work.
For a superseded record, link its replacement.
```

Mark proposals as proposed until the choice is actually made. Acceptance records
a choice; it does not imply implementation or deployment. Update the affected
current-system references when behavior changes.
