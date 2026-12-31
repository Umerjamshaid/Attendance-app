# Changelog

## Unreleased

## 1.1.10 - 2026-12-31

### Highlights

**Privacy & security** puts camera and location access together and explains what happens to each check-in.

**History** has a date strip and a cleaner timeline. Open **Statistics** to compare weeks, or **Admin tools > Audit log** to review office changes.

**Buzz** is the new black-and-white default. Your saved theme stays put. The app now refreshes your office when the server comes back.

### Improvements

- Open device settings directly from Privacy & security. Permission labels update when you return.
- Check-in details now explain that evidence retention follows the office plan.
- Startup errors use the same light and dark defaults as the rest of the app.

## 1.1.9 - 2026-12-29

### Highlights

Swipe through dates in **History** to see check-in times and devices without extra status badges. Open **Statistics** and tap a day to compare it with the same weekday last week, review your totals or open Check-in Replay.

**Buzz** is the default for new installs. Your saved palette stays selected. Sign-in now uses a silver and blue Afterglow, and the profile gauge has higher-contrast ticks.

Home now shows today's first check-in, most recent check-in and total check-ins. Admins can review office changes in **Admin tools > Audit log**.

**Office workspace** highlights today in your weekly schedule and groups team updates by author and posting time.

### Improvements

- Switching between Wi-Fi and mobile data or waiting for the server no longer immediately triggers the offline warning.
- When the server comes back, the app refreshes your office automatically. Reopening History reuses recent results for up to two minutes, even on days with no records. Pull to refresh at any time.

- Admin tools now includes an office audit log for access, roles, removals,
  rejoining, office branding and check-in window changes. Requires the Phase
  6.5 migration; no historical events are inferred.

- Filter current employees by Active or Paused access while searching. Removed
  employees stay in their own list.
- Choose Buzz in Appearance for neutral light and dark themes with blue accents.
  The profile photo, name and description are centered below the banner again.
- Retry a lost connection from any main tab. Admin check-in banners can now
  recover on refresh after automatic retries stop.
- History shows sync activity and fetches fresh records on pull-to-refresh.
  Employee search shows searchable fields and live match counts.
- Paste an email code without submitting it. Check-ins animate a checkmark
  after confirmation, and exports distinguish preparation from saving.

## 1.1.8 - 2026-12-28

### Highlights

Take a profile photo or choose one from your gallery. Preview and crop it before saving. Your display name and description now open in separate sheets.

### Details

- Pinch and drag to frame a still photo, or reset the crop. Animated photos keep their original frames.
- Settings and Profile utility pages slide up on open and respect reduced motion.
- Try the new paired palettes under Appearance. Your cover banner and tags are still yours to edit.

## 1.1.7 - 2026-12-27

### Highlights

Edit your profile beside your banner and open Settings without scrolling past your stats. Try GitHub, Rose Pine, Catppuccin or Nord in Appearance.

### Details

- Each new palette has light and dark versions and a check-in preview.
- Profile rows respond to touch and respect reduced motion.
- History keeps day filters in sync. Check-in and What's New work with reduced motion.

## 1.1.6 - 2026-12-26

### Highlights

Admins can now open employee management and attendance reports from **Admin tools** beside the bell. The new timecard animation welcomes everyone after an update.

### Details

- The check-in bell keeps its unread dot and sync indicator. Only available tools appear in the menu.
- What's New respects reduced motion and shows a still illustration when animations are disabled.

## 1.1.5 - 2026-12-26

### Highlights

Follow your check-in from photo to confirmation. Admins can catch up on office activity from the bell, and everyone gets a quick tour after each update.

### Details

- The new update panel includes an animated check-in preview and respects reduced motion.
- Sign-in uses Afterglow on supported phones. History and office photos have also been refreshed.
- Office activity alerts are in-app only. Background push is not enabled.

## 1.1.4 - 2026-12-26

### Highlights

- **Check-in progress:** Follow each step from opening the camera to checking
  your location and saving your check-in.
- **Admin alerts:** Preview unread check-ins on the dashboard. If a live
  update arrives before the record is ready, Attendance now retries.
- **Sign-in:** The Afterglow background now uses Rive on supported phones.
  Reduce Motion keeps the background still.
- **History and teams:** Expand the activity calendar in History and see
  employee photos when managing roles from Settings.

### Details

- The Admin bell indicates when the inbox is syncing. A failed refresh
  offers a retry without requiring you to leave the dashboard.
- Alerts are in-app only. The activity inbox remains available from the bell.

## 1.1.3 - 2026-12-22

### Highlights

- **History refresh:** See present and absent totals at a glance, with compact
  attendance rows grouped under pinned day headers. Today and yesterday are
  called out clearly.
- **Attendance rhythm:** Scan six months of recorded activity more easily on
  narrow screens; month labels no longer crowd one another.

## 1.1.2 - 2026-12-13

### Highlights

- **History calendar:** Browse months and tap a marked date to filter your
  records. Clear the date filter to return to all history. Days without a
  record are not marked absent.
- **Smoother sign-in:** Afterglow is sharper and loops continuously. Reduce
  Motion shows a matching still instead.
- **What's New:** The sheet opens once on Home after an app version upgrade.
  These notes are bundled and available offline.
- **Office tools:** Where enabled by your office, use the check-in area,
  recurring workdays, daily updates, or attendance exports.
- **Fixes:** History keeps dates from different years separate and fits the
  calendar controls at larger text sizes.

### Details

- History can filter records by date from a month calendar. Only recorded
  dates are selectable, and the overview and Check-in Replay are unchanged.

- The dark sign-in screen uses a sharper, continuous loop rendered from
  Rive Afterglow. Reduced motion uses a matching still. App theme preferences,
  check-in and Profile effects are unchanged.

- Office owners can set an optional check-in area. The server checks the office
  radius and GPS accuracy before uploading photo evidence, and verifies the
  area again when saving. Offices with the setting off are unchanged.

- Owners can independently enable weekly scheduling and a Daily updates feed
  in Settings > Office workspace. Admins can set recurring workdays, review
  leave requests and see today's expected, excused and late check-ins.
  Check-in-only offices do not need to enable either feature.

- Admins of offices with reports enabled can export check-ins for an office or
  one employee as CSV or PDF. Exports exclude photos, GPS and device details.

- Added a database-operator-only way to change an office's plan with an audit
  trail. Downgrades preserve existing offices, seats, records, and evidence
  expiry dates. Checkout and payment collection are not enabled.

- Office owners can view each owned office's plan, active seats, office
  allowance, evidence retention, and storage without switching offices.
  Office creation, invitations, access restoration, and role changes explain
  server-confirmed plan limits in a sheet. Email limits still have their own message.

- Added a disabled-by-default first-office pilot. Verified accounts can create
  one Free office or join with a code. Account registration reuses the email
  confirmation flow and is protected by CAPTCHA and sending limits.

- Added server-side office and active-seat limits for capped plans. Pending
  invites do not reserve seats, and existing invite-only offices keep their
  grandfathered limits. New check-in evidence uses the office's retention
  policy at submission. These changes have not been deployed.

- Prepared the office plan and subscription schema with owner-only usage
  totals. No paid plans or public signup are enabled.

- Prepared a migration that removes direct API-role grants from the hosted
  RLS event-trigger helper without changing office RPCs. Added Phase 0
  backup and restore guidance and draft privacy, terms, and account-deletion
  documentation. The migration has not been deployed.

- Foreground admin check-in banners can appear above pushed screens. Recovery
  email requests now lead directly to code entry with the reset type preselected.

- History has a Check-in Replay sheet with swipe navigation and rolling dates.
  Days without records are shown as unrecorded, not absent.
- Settings has developer support, feature suggestions, issue reports and
  animated feedback. Email opens as an editable draft, and feedback is not sent
  automatically.
- The new support area uses bundled Google Sans, Unbounded and Google Sans Code
  alongside the existing Nanum Pen Script credit.
- UI copy shares a bundled type scale across the app, with more readable
  paragraph and caption spacing. Clocks and metrics keep stable-width digits.
- A light sweep plays after a confirmed check-in, and the Profile gauge
  highlights the track as its needle moves. Both respect reduced motion.
- Support drafts open in the system email composer on iOS when Apple Mail is
  configured, or an available email app. The address and draft remain copyable.
- Profile banners decode for their displayed width and screen density, without
  changing cached GIF originals or attendance evidence.

- Added an opt-in production signing configuration. The compatible tester APK
  retains the signing certificate used by previous test builds.

## 1.1.1

### Changed

- The navigation dock respects Android system buttons and fits shorter windows.
- Attendance opens offline with local features available and company actions locked.
- About can save the bundled CV without a connection. The download arrow morphs
  into a checkmark after the PDF is saved.
- When an invitation hits the email sending limit, a sheet explains the failure
  and keeps the employee details ready for a later retry.
- Recent invite activity shows confirmed sends from this device with rolling
  digits, a seconds dial, and a rolling-hour progress arc. It does not predict
  the shared email quota.
- The attendance gauge pointer tracks the actual percentage along the arc.
- Avatar and office logo thumbnails decode at the displayed size and screen
  density without resizing cached GIF files or reducing evidence photo quality.
- The Admin inbox has All and Unread filters.
- What's New uses `gpt_markdown` for the installed GitHub release when available,
  with cached and bundled notes for offline use.
- Successful check-ins can show a queued, swipe-to-dismiss in-app banner.
- Home and check-in evidence use smaller, aligned location icons.
- Office Roles groups members by role and confirms changes inside the editor.
- Admin check-in activity groups today's and earlier events, shows an unread
  dot, and saves read status on the device separately for each account and office.
  While the app is open, private Supabase Realtime signals refresh the inbox
  and show new check-ins from other employees as banners.
- Employee Management now separates current and removed staff, keeps search
  in the toolbar, and opens employee actions in a sheet. Remove revokes office
  access without deleting check-ins; returning employees can redeem a fresh
  office code.
- Office Switch opens using the current office list, refreshes stale data after
  entry, and loads rows as they come into view. Existing office checks,
  selection motion, and haptics are unchanged.
- Graphite dark mode has more visible separators in Settings and Appearance.
- Sign out, Help Centre, and About now open as bottom sheets from both Profile
  and Settings. Help Centre can open email or GitHub, or copy the email address.
- The handwritten maker credit opens a contact sheet. About shows the
  installed version and build number.
- Settings > What's new lists these changes. Returning users see the
  highlights once after installing an update, when Home is ready.
