# Backup And Restore Runbook

Phase 0 draft. The project owner must approve the destination, retention, and
restore operators before this becomes a production procedure.

## What To Protect

- **Database:** organizations, memberships, account records, attendance,
  invitations, RLS policies, and migration history. Confirm that the selected
  backup actually includes the required Auth records, schemas, and roles. Do
  not assume a default schema-only export covers them.
- **Private files:** all three Storage buckets: `attendance-evidence`,
  `profile-media`, and `office-logos`. A database backup only has Storage
  metadata; it cannot restore the object bytes.
  See [Supabase database backups](https://supabase.com/docs/guides/platform/backups).
- **Deployment configuration:** pin the matching Git revision and inventory
  Edge Functions, Auth redirect URLs, email templates, scheduled jobs, and
  secret **names**. Keep secret values in the owner-controlled secret store,
  not alongside source code or in the restore log.

The previous Windows DPAPI recovery copy described in [Multi-office](multi-office.md)
is useful on the original Windows account. It is not proof of an off-device
restore, and it does not include Storage object bytes.

## Create And Check A Backup

1. Confirm the source project with the owner. Record the UTC cutoff, Git
   revision, and latest applied migration. The proposed pilot target is a
   verified daily backup and a fresh backup before a production migration.
2. Use the owner's approved managed database backup or an approved portable
   logical export. Export object bytes separately through an authenticated
   Storage tool. Retain a private inventory of bucket, object path, size, and
   SHA-256. Compare it to the database snapshot; flag anything missing,
   changed, or not copied. If writes race the copy, reconcile and repeat the
   affected objects before calling the backup complete.
3. Store both parts encrypted in a restricted location off the development
   PC. Keep the recovery key separately and ensure a designated restore
   operator can retrieve it without that PC. Never put a dump, object
   inventory, access key, or extracted media in Git or an APK.
4. Record backup age, verification status, and any unresolved mismatches.
   Alert the owner on a failed or missed daily backup. Apply the owner's
   approved retention window to backups as well as live data.

## Rehearse A Restore

1. Use a disposable database and a separate Storage destination with email,
   scheduled jobs, and outbound delivery disabled. Double-check the
   destination is not production. Use synthetic data first. Only restore
   real employee data to an isolated, access-restricted environment after
   separate owner approval.
2. Restore the database with a version-compatible backup tool. Verify
   migration history, row counts, required Auth records and associations,
   and RLS on both app tables and Storage. Enable the matching function
   versions with disposable credentials; do not reuse the live secrets.
3. Restore the files with the Storage API at their original bucket and
   object paths. Reconcile missing bytes or metadata before resuming
   service. Compare samples to the backup hashes and confirm no bucket
   became public.
4. Verify that an employee reads only their own permitted records, a
   same-office admin can open a permitted evidence file, and another
   office cannot. Check that expired evidence remains inaccessible. Before
   reopening a real restore, reconcile deletions and expiry since the
   cutoff so data removed since the backup is not re-exposed.
5. Record the cutoff, elapsed recovery time, successful checks, and
   unresolved dependencies without including employee data or secrets.
   Remove the disposable data and temporary decrypted files after the
   rehearsal. Rehearse before opening a pilot and after changes that
   materially affect recovery.

Phase 0's schema test rehearses restoring synthetic rows from an isolated
PostgreSQL snapshot and restoring a separate file byte for byte. It does not
verify a hosted Supabase backup, Storage export, credentials, or production
recovery time.
