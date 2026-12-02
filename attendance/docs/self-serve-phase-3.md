# Self-Serve Offices: Phase 3

A person without an office can request an account, verify their email, and
either create one Free office as its owner or join an office with a verified
account and an existing office code. A deactivated or removed membership
does not qualify an account for first-office creation. Existing invitation,
login, and recovery flows do not require the new CAPTCHA.

## What's gated

- The migration's private `attendance_internal.self_serve_settings` row starts
  disabled. Neither account registration nor the first-office RPC is active.
  Normal Supabase Auth signup stays off.
- The browser registration page is not part of the public site build.
  `OWNER_SIGNUP_URL` is absent from ordinary APKs, so the Login entry is hidden.
- Registration checks a [Cloudflare Turnstile token](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/)
  server-side against the configured hostname and the `owner_signup` action.
  Only then can the service role reserve a send and call
  [Supabase Auth invitations](https://supabase.com/docs/reference/javascript/auth-admin-inviteuserbyemail).
  A request never creates an office or membership. Existing accounts receive
  the same response wording. Request tokens and email identifiers are stored
  as digests, used for one hour and swept on subsequent registration requests.
- Pilot reservations allow one request per address and ten total per rolling
  hour. This is an app-side ceiling, not Supabase's email quota or a delivery
  guarantee. First-office requests also have a one-minute per-account retry
  limit and a one-office provisioning record.

## Staging checklist

1. Apply Phases 1 and 2 to a staging database first. Verify deployed function
   compatibility, concurrent last-seat requests, and existing office access.
2. Apply the Phase 3 migration on staging. Deploy `request-owner-signup` there.
   Keep the Auth signup, confirmations, and mail settings for production intact.
3. Host the files from [tool/owner-signup](../tool/owner-signup/) at an isolated
   HTTPS staging URL. Configure the staging Supabase URL, its publishable key,
   and the public Turnstile site key in the hosted `config.js`. Set
   `OWNER_SIGNUP_TURNSTILE_SECRET` and `OWNER_SIGNUP_HOSTNAME` only in the staging
   Edge Function environment. Use a Turnstile widget scoped to that hostname.
4. Confirm staging can deliver the existing invitation template to a test
   address, and that Auth allows the `workcheck://auth/callback` redirect. Enable
   the private switch **on staging only**:

   ```sql
   update attendance_internal.self_serve_settings set enabled = true where singleton;
   ```

5. Use the staging app with `--dart-define=OWNER_SIGNUP_URL=<staging HTTPS URL>`.
   Verify email link and code fallback, password setup, owner creation and its
   Free plan, joining a second account with an invite code, and the old
   sign-in/recovery flows. Reopen the app before and after joining to verify
   that the session restores correctly. Try simultaneous first-office
   requests and confirm only one office is created.

For a local preview, `ATTENDANCE_PREVIEW_FIRST_OFFICE=true` starts the demo at
the new setup screen. The sample join code is `DEMA 2345 DEMA 2345`. It does
not send email or write to Supabase. The normal demo is unchanged.

Keep the switch off in production until the owner has tried the end-to-end
flow on a real phone. To pause enrollment, set the switch back to `false`;
this does not remove existing offices or change member access. Phase 2 can
be rolled out separately after its own staging checks; neither phase needs
to wait for billing.
