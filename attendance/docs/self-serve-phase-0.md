# Self-Serve Offices: Phase 0 Handoff

This PR prepares the existing invite-only pilot for review. It does not turn
on signup, add a plan or billing, or deploy any live change.

## Database Permission Review

The read-only hosted inventory found one `SECURITY DEFINER` function in
`public` with anonymous execute grants: `rls_auto_enable()`. It is owned by
`postgres` and is attached to an enabled event trigger. This is a grant
finding, not a claim that the trigger helper is callable over HTTP.
The forward migration revokes direct `EXECUTE` from `PUBLIC`, `anon`, and
`authenticated` without replacing the helper, disabling the trigger, or
changing another function. A missing helper is a no-op; an unexpected
object with the same signature stops the migration. See
[Supabase advisor 0028](https://supabase.com/docs/guides/observability/advisors?lint=0028_anon_security_definer_function_executable).

| Reviewed surface | Disposition |
| --- | --- |
| `active_office_id`, `is_company_member`, `is_company_admin` | Keep authenticated execution: RLS policies and office-aware functions call these helpers. |
| `resolve_office_context`, `current_employee`, `my_offices`, `switch_office` | Keep the signed-in bootstrap/switcher grants and legacy overloads. |
| `create_office`, `update_office`, `update_office_fields`, `set_office_role`, `company_employees`, `save_attendance_policy` | Keep signed-in execution with the existing office and role guards. Keep older signatures for installed clients. |
| `my_office_invitations`, `accept_office_invitation`, `create_office_invite_code`, `redeem_office_invite_code`, `remove_office_employee`, `reinvite_removed_employee` | Keep signed-in execution; recipient, office, or admin checks stay on the server. |
| Edge Function helpers, including submission leases, invitation completion, and deleted-media cleanup | Keep the existing server grants. No client-side access is widened. |

The service-only `employee_invitations`, `office_invite_codes`, and
`submission_attempts` tables have RLS and no client SELECT grants. Their
no-policy advisory is intentional; adding permissive policies is not a fix.
Review the authenticated RPC advisories with the owner before accepting them
for the pilot. Leaked-password protection remains disabled; review the
[Supabase plan requirements](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection)
before making any paid or live setting changes.

## Verification

- Full Flutter suite: 337 passed.
- Flutter analysis: three pre-existing warnings for test-only calls in the
  screenshot capture tool, plus one pre-existing initializing-formal info in
  the company backend. No Dart files changed for Phase 0.
- Deno mocked handlers and validation: 18 passed. No real invite was sent.
- Isolated PostgreSQL suite: passed with the helper absent, with an unexpected
  signature rejected, and with a fixture event trigger present. The trigger
  still enables RLS after the revoke. An explicit service grant and all other
  application function grants are preserved. Existing tenant, attendance,
  invite, and least-privilege regressions passed.
- Restored synthetic check-in and Storage metadata into a fresh PGlite
  database; restored the associated sample file separately and matched its
  bytes. This is not a hosted database/Storage restore or a live device run.

## Owner Gate

1. Review the [backup and restore runbook](backup-restore.md). Approve
   off-device encrypted backup coverage and verify a real backup can restore
   both the database and private files into an isolated destination.
2. Review the [privacy, terms, and deletion drafts](privacy-and-terms-draft.md).
   Decide the approved retention periods, policy owner, and repository
   license separately. A working deletion request process is still required
   before opening public signup.
3. Decide how the pilot will send invite and recovery emails and whether to
   enable leaked-password protection. No sender or billing changes are in
   this PR.
4. Before any separately approved production deployment, rehearse on a
   production-shaped disposable Supabase project, confirm that the migration
   role owns the expected helper, and record its current ACL. After deploying,
   check the grants, trigger status, advisor output, and existing office
   flows. If compatibility requires recovery, use a reviewed forward grant
   correction with only the necessary role; do not regrant `PUBLIC` by
   default, reset the database, or drop the trigger.

Do not start Phase 1 until the owner approves the remaining risks and gates.
