# Phase 5: Manual Office Billing

This first step lets the project operator assign an existing plan after a
manual billing decision. It adds no plans, prices, checkout, payment triggers,
or mobile controls. Office owners still read their own plan in Manage Offices.

## Operator Runbook

Use a privileged database operator session, such as the Supabase SQL Editor as
the project administrator. Do not grant this function to office admins, the
public Data API, or the app's service role. Run on a disposable copy first.

1. Confirm the exact office ID, its current plan, and the agreed target plan.
   Inspect the subscription status and provider references first. Do not use
   a plan change as proof of payment or to reactivate a subscription.
2. Call the function with the expected current plan and an internal support or
   invoice reference. This is an example, not a live command to run as-is:

   ```sql
   select attendance_internal.set_office_plan_manually(
     '00000000-0000-0000-0000-000000000001',
     'grandfathered',
     'free',
     'Pilot plan change, ticket PLAN-123'
   );
   ```

   `true` means the plan and audit event committed together. `false` means the
   requested plan is already assigned and no new event was added. A conflict
   means the office is now on a different plan: review it before retrying.
   A subscription with gateway references is rejected, even for a no-op.
3. Check `attendance_internal.office_plan_changes` for that
   `organization_id`, ordered by `id desc`. It records both plan codes, the
   reason, time, and database session login. Shared SQL Editor logins are not
   individual identities; use a traceable ticket and omit secrets or employee
   details. Use the function rather than editing the subscription row directly.
4. To reverse an assignment, use the same function with the current and
   previous codes in reverse order and a new reason. Previous events stay.

## Downgrades

- Existing offices, active employees/admins, and check-in history stay intact.
  Owners over the new cap can still use their offices. Existing enforcement
  blocks adding offices or seats beyond the new limits.
- New check-in evidence uses the assigned plan's retention. Existing evidence
  keeps its original expiry deadline; a downgrade never purges it early.
- Plan assignment does not change subscription status, period end, payment
  grace, cancellation, or gateway ownership.

## Before Checkout

Approve plan prices, select a gateway that can pay out to the business, and
agree on cancellation and failed-payment behavior. The next step needs signed,
idempotent webhook handling and sandbox tests. This migration has not been
deployed.
