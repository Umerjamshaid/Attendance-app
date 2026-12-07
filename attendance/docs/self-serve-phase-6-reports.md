# Phase 6.1: Attendance exports

Android and iOS: use **Admin > Attendance reports** or **Check-in logs > Export
employee report**. Choose up to 31 office calendar days, CSV or PDF, then a
destination in the system file picker. A report contains recorded check-ins,
not inferred absences. Empty periods do not create a file.

## Rollout

Apply `20261207194151_office_attendance_reports.sql` to staging before enabling
the Flutter build. The migration does not change any plan. A billing operator
must explicitly enable the JSON boolean `plans.feature_flags.attendance_reports`
on an approved plan; this affects every office on that plan. Set it false
to withdraw access. No checkout, plan price or production deployment is included.

The database validates the signed-in admin, selected office, membership,
subscription and entitlement on each export. A missing flag is false. Active
and trialing subscriptions qualify; past-due subscriptions use the existing
seven-day grace period. At 1,001 rows the RPC requests a shorter interval or
single employee rather than returning a partial report. Filters use the recorded
office day; display times use the office's current time zone. Employee names
come from current profiles; employee codes come from the check-in.

## Design and acceptance

The format picker is an original Attendance widget using the Portal Labs spring
curve, Material button semantics and the app's reduced-motion setting. The PDF
uses bundled Inter and [Noto Naskh Arabic](https://github.com/notofonts/noto-fonts/tree/ffebf8c1ee449e544955a7e813c54f9b73848eac/hinted/ttf/NotoNaskhArabic)
with its accompanying OFL. CSV retains Unicode text and guards against
spreadsheet formulas. Neither format contains evidence, GPS or emails.

On a staging device verify both entry points, save and cancel, then open each
format with a local viewer. Switch offices or sign out before saving: a stale
request must not open the picker. Previously exported files belong to the recipient.
Next separate Phase 6 PR: shifts, lateness rules and leave requests.
