# Self-Serve Offices: Phase 4

In **Manage Offices**, each office the user owns and actively administers
has a **Plan & usage** action. It does not switch the active office. The screen
reads the assigned plan and usage for the requested office through the
[Phase 1](self-serve-phase-1.md) owner-only Data API. Both reads must succeed
before the screen shows usage. Missing data is not displayed as zero. Use
**Refresh plan** to fetch a new snapshot. The screen stays bound to the
requested office and invalidates data if the account or owner access changes.

- Employee and admin usage counts active memberships. Pending invitations
  do not reserve seats. Grandfathered plans have no seat cap.
- The page shows the selected plan's office allowance, not a count of offices
  owned by the account. [Phase 2](self-serve-phase-2.md) still enforces the
  lowest finite allowance across an owner's offices.
- The retention value applies to new evidence. Storage covers evidence and
  office logos; the app does not infer a storage limit.

When the server rejects office creation, an invite or re-invite, access
restoration, or a role change because of a plan limit, the app explains the
rejection in a bottom sheet. A rejected invite or role change leaves the
user's input in place. Email sending limits use a separate sheet.

No payment is collected in the app. The optional `OFFICE_UPGRADE_URL` build
define is unset by default. If configured with a public HTTPS URL, the limit
sheet offers it only to an owner with active admin access to that office.
Keep it unset until the destination and distribution channel have been
approved. External purchase
links depend on the store, storefront, and applicable program; review the
[Apple App Review Guidelines, section 3.1](https://developer.apple.com/app-store/review/guidelines/#payments)
and [Google Play Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738)
before enabling the link in a store-distributed build.

Phase 4 adds no migrations or function deployments. The owner screen depends
on Phase 1, and automatic cap feedback needs the Phase 2 migration and
updated employee-management function. No live Supabase changes are part of
this phase.
