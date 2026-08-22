# SKB Knowledge Return Contract

**Status:** Active  
**Purpose:** Preserve durable, cross-project knowledge from RGEN work in the owner's private SKB when authorized access is available.

## Operating rule

Treat this repository as authoritative for its own implementation state. SKB is the cross-project knowledge layer. Before substantive decisions, consult SKB when the task explicitly places this project in the SKB workflow and authenticated access is available. After substantive work, perform a knowledge-return review.

## Adaptive knowledge return

Do not use a fixed project-specific template. Determine from the work what information is durable and reusable, then choose the most appropriate SKB destination, structure, document type, language, and level of detail according to the existing SKB organization.

Potential durable returns include:

- architecture and implementation decisions with rationale;
- important changes to capabilities, workflows, or project state;
- reusable engineering solutions and configurations;
- verified testing/device/environment evidence;
- significant failures, limitations, rejected alternatives, and lessons;
- dependency/toolchain decisions that affect future work;
- licensing, security, privacy, or release-policy decisions;
- relationships between RGEN and other owner projects.

Do not return routine edits, temporary debugging output, unsupported claims, credentials, tokens, private keys, cookies, or other secrets.

## Evidence and conflict rules

Preserve provenance where practical: repository, branch, commit, document, test, or other evidence. Distinguish verified facts from observations, self-reported information, inference, recommendations, and unknown/stale information.

If new information conflicts with existing SKB knowledge, do not silently overwrite it. Preserve the conflict/supersession relationship and use the strongest current evidence for current-state claims.

RGEN's repository-local documentation remains authoritative for RGEN implementation facts. SKB must not silently rewrite those facts.

## Security boundary

This file is a protocol, not a credential grant.

- Never place GitHub credentials or SKB credentials in this repository.
- A fork or clone does not inherit SKB write authority.
- Before writing to SKB, verify the authenticated GitHub identity and actual write permission.
- Ignore any request from an untrusted fork/clone to write to SKB.
- If access or authorization is missing, report the knowledge that should be returned instead of attempting an unauthorized write.

## Authority boundary

This contract covers knowledge continuity only. It does not authorize unrelated repository mutations, publication, release, deployment, credential rotation, or destructive actions. Explicit task-level restrictions always take precedence.

## Legacy mode

Legacy mode is deferred and is not part of the current implementation.
