# Phase 6.4: Admin alerts

Foreground: the Admin bell indicates an inbox read. A failed read offers
retry on the dashboard unless access was denied. Live signals retry at
1, 2, 4 and 8 seconds; a banner needs an authorized, unread check-in ID.
These retries do not recover broadcasts the device never received.

Background: `20261226080000_admin_push_outbox.sql` is a local migration only.
With no registrations it queues nothing. The private tables are not client
APIs. The trigger queues IDs, never employee names, GPS or photos. The
pending view rechecks active office and admin role, excludes self and drops
expired candidates from view. It does **not** send or purge messages.

Before enabling delivery:

1. Configure the Android and/or iOS push provider. Keep delivery credentials
   server-side. Add explicit opt-in from the inbox, never at startup.
2. Add a trusted registration endpoint that derives identity and office
   from the authenticated session. Remove registrations on opt-out, sign-out,
   token rotation and office or role changes. Never reassign an existing ID.
3. Add a restricted worker with atomic claims, deduplication, a final
   permission check, generic lock-screen copy, bounded retries, invalid-token
   cleanup and deletion of completed and expired jobs. Do not expose the
   private schema. Suppress duplicate foreground banners.
4. Test in staging with two phones, including account switching and
   demotion while queued. Confirm taps open the authorized office inbox.
   Deploy only after those checks; do not register production devices yet.
