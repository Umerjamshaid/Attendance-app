# Self-Serve Offices: Phase 1 Handoff

Phase 1 adds plan metadata and a read-only usage surface. It does not
enforce limits or change invite-only onboarding, retention, checkout, or the
app UI. The migration is not deployed.

## Plans And Compatibility

| Plan | Offices per owner | Active employees | Active admins | Evidence retention |
| --- | ---: | ---: | ---: | ---: |
| Grandfathered | No plan cap | No plan cap | No plan cap | 90 days |
| Free (proposal, not assigned) | 1 | 5 | 1 | 30 days |

`NULL` caps mean no plan cap, not zero. Neither plan changes the current
access or evidence-cleanup rules. The migration creates one active,
non-expiring Grandfathered subscription per existing office, including
legacy offices with no recorded owner. It does not assign ownership.
A private insert trigger provisions the same subscription for new
invite-only offices until self-serve onboarding defines an explicit
assignment. The trigger is installed before the backfill to preserve
coverage if offices are created during the migration.

## Data Access

- `plans` holds capabilities and retention. A signed-in owner can read
  only plans assigned to offices they own and still administer.
- `organization_subscriptions` holds one row per office. Owners can
  select `organization_id,plan_code,status,current_period_end`; request
  those columns explicitly, not `*`. The provider and provider IDs are
  server-only. Only the server role can create or update subscriptions
  or change plan metadata.
- `organization_usage` returns `organization_id,active_employees,active_admins,storage_bytes`.
  It counts active roster entries by role, without pending invites or
  paused/removed employees. Storage counts measured bytes in the office's
  evidence and logo prefixes, including files still awaiting cleanup.
  Account-level profile media is excluded. Objects with no usable size
  count as zero. The view does not expose object names, photos, or
  employee details.

The usage view respects the owner's subscription policy. Its private
aggregation function repeats the office and active-owner checks; clients
are not granted access to the private schema or additional Storage rows.

## Validation And Next Gate

The isolated PostgreSQL suite applies the migration to pre-existing
offices and covers provisioning, owner and cross-office access,
non-owner admins, employees, anonymous callers, owner deactivation,
client write denial, hidden provider references, and the usage calculation.
Existing invite, office, attendance, and restore cases remain in the suite.

Before Phase 2, approve the plan names and limits and decide whether any
paid tiers belong in the first pilot. Prices and payment provider choices
are not part of this PR. Do not enforce the proposed Free limits or shorten
retention without that approval. A separate rollout decision is required
before applying any migration to the live project.
