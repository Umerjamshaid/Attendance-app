# Phase 6.5: Office audit log

Open **Admin > Admin tools > Audit log** as an active office admin. The screen
shows at most 50 recent changes, newest first, in the office time zone. Refresh
manually or resume the app to reload. A change of account, office or role hides
the previous list. Demo entries are examples, not production data.

## Scope

Apply `20261228120000_office_admin_audit.sql` after the existing migrations.
No production deployment is part of this change. Older servers report that
the log is not set up. There is no backfill.

- The selected office and active admin role are checked on every read.
  The public invoker RPC resolves the private reader at definition time.
  Clients cannot insert, update, delete or directly select the event table.
- Membership triggers record promotion, demotion, removal and rejoining.
  A rejoin is attributed to the person redeeming the invitation. The existing
  service-only access RPC records pause/restore using its validated acting
  admin, not the service session. Office triggers record changes to name,
  logo and attendance window. No-op and rolled-back changes leave no events.
- Actor and affected employee codes are snapshots. A missing actor is shown
  as System. No names, emails, photo paths, location data, invitation codes,
  or before/after row dumps are copied. The 50-row read limit is not a
  retention policy. Events persist until office deletion; decide retention
  before rollout. This is an operational log, not a tamper-proof archive.
- Normal check-ins stay in the bell inbox. Billing, invites sent, shifts,
  geofence changes, failed attempts and direct maintenance writes to the
  active flag are outside this first scope. Background push remains deferred.

## Staging before rollout

1. Rehearse the full migration chain against a disposable backup. Verify that
   the deployed access RPC still matches the previous version in the repo
   before replacing it; do not overwrite untracked server-side changes.
2. In two test offices, change a role, pause/restore access, remove and
   reinvite an employee, then change a logo and the attendance window. Check
   that the correct office codes, order and local timestamps appear.
3. Switch offices during a read and demote the viewer on a second device.
   Refresh and verify revoked access, including directly through the RPC.
   Verify a device with no network can reconnect without stale results.
4. Run the PostgreSQL fixture in `test/backend_schema_test.mjs`, the shared
   Deno handler tests, Flutter analysis and Flutter tests. Obtain approval
   before deploying. No client keys or new provider credentials are needed.
