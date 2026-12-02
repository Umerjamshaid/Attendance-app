# Privacy, Terms, And Account Deletion Draft

**For owner and legal review. Not published and not a statement of compliance.**
This describes the company-connected app. Confirm the operator, jurisdictions,
retention periods, and support procedure before publishing anything below.

## Privacy Notice

P Attendance records office attendance. The service uses your email to manage
account access and recovery, and office membership details such as your name,
employee identifier, department, and role to show the right records. The
service stores profile pictures and banners you choose to upload.

When you choose to submit a check-in, the app sends a photo, a location
reading and its accuracy, the attendance time, and device or app-installation
details used to process and verify the submission. The app does not
continuously track location. The demo uses sample attendance data and does not
upload a real check-in.

Your office uses these records to manage attendance. Active authorized office
admins can review attendance evidence for their own office. The service uses
Supabase for hosting, authentication, and file storage, and the configured
email service for account messages. Suggestions and issue reports open an
editable email draft; they are not sent until you choose to send them.

The pilot is configured for 90-day check-in evidence expiry. Older evidence
becomes unavailable through the app even if scheduled cleanup is delayed.
Minimal attendance history may remain. Profile media and account data follow
their own retention rules, and backups follow a separate schedule. Confirm
the live cleanup and backup schedules and state which record types may be
retained, why, and for how long in the published notice.

For access, correction, or deletion requests, contact P Attendance through
Help Centre. For attendance corrections or questions about your workplace's
use of the records, contact your office administrator. The published notice
must identify the service operator and describe how it and participating
offices handle these requests.

## Terms Of Use

Use the account assigned to you and submit accurate attendance for yourself.
Do not share credentials, impersonate colleagues, or upload unrelated or
unlawful material. Report suspected account misuse to your office admin or
Help Centre.

Office admins must limit access to authorized staff and use check-in evidence
only for legitimate attendance purposes. Inform employees about photo and
location capture and follow the approved privacy, retention, and correction
procedures. An office may remove access without deleting its attendance
records.

P Attendance records check-ins. It does not decide payroll, whether someone
was expected at work, or whether a missing check-in was an absence. Use the
office's correction process for missing or disputed records. The pilot does
not promise an uptime level or a paid subscription; those terms require
separate review before launch.

## Account-Deletion Request Spec

- **Entry points:** Settings > Account > Request account deletion and a
  public P Attendance web page that accepts a request without forcing the
  user to reinstall the app. Explain the distinction between account
  deletion and removal from a single office. See
  [Google Play's account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111).
- **Verification:** require recent authentication in the app, or verify
  control of the account email for a request made on the web. If access to
  the inbox is lost, route the request to support for verification before
  acting. Never request the account password. Acknowledge requests, provide
  a reference and next steps, and make repeat submissions resolve to the
  same open request.
- **Office continuity:** an owner can submit a request even if an office
  needs a successor. Support coordinates an approved transfer or closure
  before fulfillment. Do not leave an office ownerless or revoke its last
  active administrator. Verify the supported transfer path before launching
  the request workflow; it is not part of this change.
- **Fulfillment:** identify the account across all offices. Review
  memberships, invitations, Auth sessions, profile media, attendance rows,
  evidence, and backup copies before making changes. Remove or anonymize
  associated data where permitted, revoke access when fulfilled, and
  explain any explicitly approved retention obligation. Do not directly
  delete the Auth row as a shortcut: ownership and attendance references
  must be handled first. Include failed cleanup, retry, and backup expiry
  in the fulfillment checklist.
- **Acceptance before signup:** test a member in two offices, an owner,
  a last active admin, duplicate requests, an unverified request, and a
  partial cleanup. Approve the published retention and notice copy and
  provide the working in-app and web paths before opening public signup.

Phase 0 specifies these behaviors only. It adds no deletion endpoint, consent
collection, new data handling, or live policy page.
