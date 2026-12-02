# Self-Serve Offices: Phase 2

Phase 2 enforces the plan rules introduced in [Phase 1](self-serve-phase-1.md).
This is a backend foundation, not a billing or public signup launch.

## Office and seat limits

- The draft Free plan allows one office per owner, five active employee seats
  and one active admin seat. The owner uses a seat according to their membership
  role. The server reads the caps from the assigned plan.
- Invite-only offices are provisioned as `grandfathered`. They have no office
  or active-seat cap and retain new check-in evidence for 90 days.
- Office creation checks the prospective owner's total owned offices against
  the smallest finite office cap across those offices. This also covers
  accounts with a mix of capped and grandfathered offices. Ownership transfer
  is not exposed and would need its own cap check before it is introduced.
- An invitation is not a reserved seat. New invitations are blocked if the
  target role is full. Joining, reactivation and role changes into a full role
  are also blocked. A rejected, otherwise valid invite code can be tried again
  after a seat opens. A plan change does not remove existing members.

## Check-ins and evidence

Active and trialing subscriptions can accept new check-ins. A past-due
subscription can accept new check-ins until seven days (168 hours) after
`current_period_end`, a proposed grace period to confirm before rollout.
Canceled subscriptions and past-due subscriptions without an end date cannot
accept new check-ins. The rule does not stop people from reading history or
retrieving the receipt for an already completed check-in.

New evidence expires after the plan's retention period, measured from the
server's check-in receipt time: 30 days on Free and 90 days on the
grandfathered plan. An earlier explicitly supplied deadline is respected.
Retention changes are prospective: previous evidence keeps its saved deadline.
The cleanup worker keeps using those deadlines; its schedule and orphan
handling do not change.

## Rollout

Test against staging before enabling any capped or paid plan. Apply the
migration before deploying the updated `manage-employees` and
`submit-attendance` Edge Functions. Smoke-test office creation, simultaneous
requests for the last seat, invitation retries, check-in retries, and evidence
expiry. Verify that existing office subscriptions are still grandfathered.

The API returns `office_count_limit`, `office_employee_limit`, or
`office_admin_limit` when capacity is exhausted, `office_subscription_inactive`
for paused check-ins, or `office_plan_unavailable` if the office's plan cannot
be determined. The app translates these errors into user-facing messages.

No production migration or function deployment was part of Phase 2
development. Phase 3 should keep public signup disabled until that rollout and
its operational checks are explicitly approved.
