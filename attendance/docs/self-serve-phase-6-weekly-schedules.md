# Phase 6.2: Optional scheduling and daily updates

Existing offices keep check-in only. Scheduling is an office preference, not a
price or an entitlement inferred from plan name. Only an active owner in the
selected office can enable it by inserting its ID into `office_scheduling`.
Deleting the opt-in hides and disables schedules without deleting assignments.
Legacy ownerless offices remain check-in only until ownership is resolved.

Admins assign one local start time and an explicit grace period per employee and
ISO weekday (Monday = 1). Missing weekday means not scheduled. Employees can read
their own assignments only. The office check-in window remains independent.
These are current weekly templates, not historical payroll records: do not
retroactively classify old check-ins using today's templates.

## Office workspace

Open Settings > Office workspace. Active owners can enable scheduling, Daily
updates, both or neither. Admins can edit weekly days individually, see today's
roster and approve or decline another employee's single-day leave request.
Employees can see their own week and request leave. There are no absence
penalties. The first recorded check-in wins: past the saved deadline is Late;
the deadline itself is On time. Approved leave excuses a scheduled day without
a check-in. Pre-migration check-ins do not acquire retroactive deadlines.

Daily updates is one text feed per office, showing the latest 100 posts.
Active members can post up to 2,000 characters. Author identity and time are
server-controlled. Retry uses the same request ID and office. [Postgres Changes](https://supabase.com/docs/guides/realtime/postgres-changes)
refreshes the open feed, with a foreground refresh on resume and a 30-second
fallback. Disabling a module hides its data without deleting it.

The confirmation stamp is authored in `tool/rive/update_sent/scene.rml` and
rendered locally as a one-shot WebP. Flutter displays it only after a confirmed
post; reduced motion uses text alone. No Rive account upload or native runtime.

## Staging checks

Apply the three December 8 migrations in order before testing the Flutter build.
Use an owner and employee on two devices: independently toggle both modules,
assign a weekly day, request and approve leave, post a daily update, switch
offices mid-send, and confirm the other office cannot read it.
