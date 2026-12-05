<!--
Sync Impact Report
- Version change: unversioned scaffold → 1.0.0 (first project-specific baseline)
- Modified principles: none (no prior adopted principles)
- Added principles: Declarative Source of Truth; Local Validation Before Production;
  Secrets and Access Are Scoped; Recoverability Before Risk; Operational Verification
- Added sections: Core Principles, Platform Constraints, Change Workflow, Governance
  (first substantive content in the scaffold's existing section slots)
- Removed sections: none
- Deferred: TODO(RATIFICATION_DATE): record the date the maintainer adopts v1.0.0.
Remove this report before committing.
-->

# Homelab Constitution

## Core Principles

### I. Declarative Source of Truth

Infrastructure changes MUST be recorded in the versioned configuration that owns the
affected resource. Changes to Flux-managed resources MUST go through Git; if emergency
intervention is needed, the operator MUST record it and reconcile it with Git after
stabilization so the next reconciliation does not undo the fix.

### II. Local Validation Before Production

Changes MUST pass the applicable render, syntax, or plan checks before production use.
Changes that affect runtime behavior MUST also be exercised in a local VM or local cluster
when that environment can reproduce the affected behavior. When it cannot, the maintainer
MUST approve a bounded production verification plan that states what could not be tested.

### III. Secrets and Access Are Scoped

Usable credentials MUST NOT be committed in plaintext or written to logs or review output.
Versioned secrets MUST use SOPS encryption or references to an approved secret store.
Changes that expand privileges or expose a service publicly MUST document who needs access
and why the proposed scope is the minimum required.

### IV. Recoverability Before Risk

Before a change that can delete, migrate, or make persistent data inaccessible, the
operator MUST verify a recent backup or snapshot by testing a restore and document the
recovery procedure. Changes that could interrupt ingress, DNS, or host access MUST
document a rollback path that does not depend on the access being changed.

### V. Operational Verification

The rollout plan for each production change MUST specify observable success and rollback
criteria. The operator MUST check the affected reconciliation or service health and verify
the affected user-facing path, if any, before marking the rollout complete.

## Platform Constraints

- Keep host provisioning in `debian-install/` and `ansible/` for the Debian path and
  `nixos/` for the NixOS VM path. Keep Kubernetes desired state in `kubernetes/` and
  OpenTofu-managed resources in `opentofu/`. An ownership move MUST document the handoff
  so two tools do not manage the same settings concurrently.
- Put cluster-specific differences in Kustomize overlays or components. Local inventories,
  variables, and overlays MUST NOT target production or require production credentials.
- Any manual bootstrap prerequisite that cannot be represented in the owning configuration
  MUST be documented with its target environment and the point where automation takes over.

## Change Workflow

1. Record the affected hosts, clusters, or provider environments and identify the owning
   configuration before making a change.
2. Record validation results in the change review. Review a rendered manifest diff for
   Kubernetes changes, run syntax checks for host automation, and review the plan for
   OpenTofu changes against the intended environment before applying them.
3. Obtain maintainer approval for production changes before rollout. Check the target
   inventory, cluster context, or provider workspace immediately before applying changes.
4. Compare the observed rollout with the success criteria. Stop or roll back if a rollback
   criterion is met, and record the result in the change review.

## Governance

This constitution takes precedence over conflicting project guidance. Every change review
MUST identify applicable rules and record the evidence of compliance before merge. When
an outage requires bypassing the normal workflow, the operator MUST record the action,
rationale, and follow-up verification after stabilization.

Amendments MUST state the proposed wording, rationale, and impact on existing practices.
The maintainer MUST approve amendments before merge. If existing practices must change,
the amendment MUST include a migration plan. Preserve the original ratification date
and update the last-amended date with each amendment.

Use semantic versioning: MAJOR for incompatible rule removals or redefinitions, MINOR
for new rules or materially expanded guidance, and PATCH for clarifications that do not
change obligations.

**Version**: 1.0.0 | **Ratified**: TODO(RATIFICATION_DATE): Record adoption date. | **Last Amended**: 2026-11-20
