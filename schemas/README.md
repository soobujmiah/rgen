# Schema definitions — adoption status

**This directory holds definitions, not stores.** Nothing in it is a second source of truth,
and no file here may be cited as the reason to create a parallel index, ledger, registry or
event system. A schema becomes authoritative only where a validator or workflow consumes it.

Verified 2026-08-28 by searching every `*.py`, `*.md`, `*.yml` and `*.yaml` file in the
repository: **no script, workflow or document references any file in `schemas/`**. Each schema
below is therefore a *reserved design*. The live mechanism column names what SKB actually uses
today, so an agent does not rebuild something that already exists.

*Update, later on 2026-08-28:* `knowledge-record.schema.json` (below) is now **consumed** by
`scripts/validate_knowledge_records.py`, which compares the schema's enums and required keys
against its implementation vocabularies on every run (`SCHEMA_DRIFT` is an ERROR).

*Update, 2026-09-25:* `project-event.schema.json` and `project-registry.schema.json` were
**adopted and rewritten** by owner decision
`operations/decisions/2026-09-25--skb--deterministic-repo-knowledge-sync.md`. They no longer
describe the reserved designs summarized in the original 2026-08-28 status column (this file's
prior revision, kept in git history, has that text verbatim) — they now describe the live
`.repo/project.yaml` and `.repo/events/*.yaml` files produced by `tools/repo_knowledge/`. See
`governance/DETERMINISTIC_STATE_SYNC_POLICY.md` and `governance/REPO_STATE_PROTOCOL.md`.

| Schema | Declares | Live mechanism that already covers it | Status |
|---|---|---|---|
| `knowledge-record.schema.json` | one claim-level knowledge record: identity, status, confidence, provenance, freshness, supersession | `knowledge/records/*.md` registry + `scripts/validate_knowledge_records.py` + `scripts/query_knowledge.py`; contract in `knowledge/records/README.md` | **Active — consumed by `scripts/validate_knowledge_records.py`** (enums/required keys cross-checked each run). Adopted by owner-mandated decision `operations/decisions/2026-08-28--skb--knowledge-record-registry.md`. |
| `evidence-ledger-entry.schema.json` | one evidence record: claim, level, source, status | `evidence_level` + `technical_authority` + `last_verified` in `projects/state/` (`governance/PROJECT_STATE_SCHEMA.md`); `evidence[]` + `verification` in return events; `assertion -> source + confidence` in `graph/queries/evidence-trace.md`; per-claim `provenance:` in `tools/continuity/CONTINUITY_STATE_SCHEMA.md` | **Reserved — do not instantiate.** A ledger would duplicate the claim → evidence → verification chain SKB already carries. Adopting it requires an explicit owner decision. |
| `project-event.schema.json` | one deterministic `.repo/events/*.yaml` record (`build`, `test`, `ci`, `release`, `phase_change`, `sync`, …) with `status` and optional `evidence_level`/`supersedes` | `tools/repo_knowledge/` CLI (`collect`/`sync` commands), validated by `tools/repo_knowledge/core.py`; still distinct from the knowledge-return event format in `operations/knowledge-return/events/` — do not merge the two. | **Active — adopted 2026-09-25**, pilot repository `soobujmiah/skb`. |
| `project-registry.schema.json` | one deterministic `.repo/project.yaml` record: head commit, version, phases, build/test status, last successful/failed build, sync status | `tools/repo_knowledge/` CLI, pilot repository `soobujmiah/skb`. `governance/PROJECT_STATE_REGISTRY.md` (markdown) remains authoritative for the human-judgment fields (`status`, `strategic_priority`, `maturity`, `next_gate`) that this schema deliberately does not carry. | **Active — adopted 2026-09-25**, pilot repository `soobujmiah/skb`. Rollout to other repositories requires a separate reconciliation pass per `governance/DETERMINISTIC_STATE_SYNC_POLICY.md` §8. |
| `recommendation.schema.json` | an intelligence-layer recommendation with `confidence`, `evidence[]`, `conflicts[]`, `human_decision` | `standards/intelligence-operating-workflow.md`, `standards/human-authority-gate.md`, `operations/decisions/` records | **Reserved.** Recommendations remain prose + decision records; the `human_decision` gate is enforced by governance, not by a validator. |

## Rule for agents

Before creating a store that one of these schemas would describe, check the "Live mechanism"
column and `INDEX.md`. If the concept is already represented, extend that representation or
record the gap as `UNKNOWN` for the owner. Schema presence is not adoption, and adoption
without an owner decision is out of scope for a documentation or knowledge-quality task.

The two rows adopted 2026-09-25 are the one exception recorded in this file: they were reserved
designs until an explicit owner decision authorized rewriting and instantiating them. That
authorization does not extend to `evidence-ledger-entry.schema.json` or
`recommendation.schema.json`, which remain reserved.
