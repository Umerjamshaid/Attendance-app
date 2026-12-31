# Home And History UI Handoff

Updated: 2026-11-09. Current branch: `codex/centered-swipe-navigation`.
Backend review fixes were already saved in `6bdb462` before this UI task.

## Explicit User Decisions

- Preserve the existing Home and History presentation. Backend integrations must
  not silently replace these summaries or redesign other screens.
- Home keeps **Your attendance**, today's **Not yet / Present** status, the
  colored-dot **Today**, **This month**, and **Day streak** labels and dividers.
- History keeps **Overview**, the monthly progress ring, **Current streak**,
  **Overall rate**, **Days present**, and **Days absent**, followed by its existing
  date-grouped records.
- Restore these in both the public demo and signed-in company path. The legacy
  path uses the same components. Do not hardcode today's status to "Not yet".
- Admin was explicitly out of scope. Leave Admin, the floating navigation,
  Profile/Settings, authentication, uploads, and private integrations unchanged.
  Further visual changes require an explicit user request.

## What Changed

- Home always uses the existing `AttendanceSummaryCard` instead of substituting
  `CheckInSummary` for the public backend.
- History always uses its existing overview instead of the public replacement.
  Its overall rate uses the displayed present/absent totals, so repeated uploads
  on one day do not lower a rate based on distinct recorded days. No provider,
  schedule, absence-inference, server, or payroll rules were added or changed.
- Existing colored dots, dividers, themes, typography and animations remain.
  Labels can wrap at large text sizes; the History ring/facts stack only when
  available width requires it. Reduced motion disables Home metric transitions.
- Added `test/attendance_overview_test.dart` and dedicated light/dark golden
  images. They cover both public modes, changing today's state, duplicate
  submissions, 320dp/large layouts, 2x text and reduced motion.
- Golden tests load a local Inter font fixture with its SIL license under
  `test/support/fonts`. This fixes placeholder-font renders without changing
  production typography, app assets, packages, or the existing golden baselines.

## Resume Safely

- Read this note before changing these screens. Keep reference golden tests
  meaningful; do not regenerate them to approve an unrequested redesign.
- Run `flutter analyze` and `flutter test` after edits.
- The UI-only restoration did not rebuild an APK. The subsequent requested
  build is recorded under **APK Follow-up** below.
- For public-only build verification, use only Git-visible public sources. A
  nested verification copy previously reused stale compiler output. Give the
  copy its own dependency configuration, run `flutter pub get` after any clean
  has finished, and verify that the packaged app contains the intended changes.
  Never clean the original/private build to troubleshoot an isolated copy.
- Private sources remain local and ignored. Do not delete or stage them.
- The previous CodeRabbit docstring recheck was rate-limited, and its local CLI
  could not authenticate. Do not claim that external check passed without a new
  result. These service settings were not changed during the UI restoration.

## Verification At Handoff

- Full Flutter regression suite: 50 tests passed. The seven new overview tests
  also passed after finalizing their golden image backgrounds.
- `flutter analyze --no-pub`: no issues found.
- Inspected all four light/dark reference images with readable Inter typography.
- Private source hashes are unchanged; no Admin, navigation, provider, backend,
  dependency, or production theme files were modified.
- No APK was rebuilt, no live backend settings were changed, and no real-device
  camera/upload verification was performed for this UI-only task.

## APK Follow-up

On 2026-11-06, built the requested public ARM64 release APK from UI source commit
`88c4726`. It replaces the previous artifact at
`.dart_tool/public-verification/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`
and is approximately 20 MB. The APK is a local ignored artifact, not a Git file.

The isolated copy contained neither private source file. Its own package
configuration was verified, and only its Dart build caches were cleared to force
fresh compilation while preserving native caches. Packaged UI/session markers
passed; private integration markers were absent. Private source hashes are
unchanged. No application code or live settings changed during this build.

SHA-256: `59BD126D5C64C64B2BF245D25A4622B862067ADA05F4E62AEEB177344C5432EA`.
The existing debug signing and shared application ID remain unchanged. This is
a release-mode test artifact; installing it can replace the private app. Actual
phone camera/upload verification is still separate from build verification.

## Navigation Follow-up (2026-11-09)

The user explicitly approved these navigation changes, superseding the earlier
instruction to leave the dock's placement unchanged:

- Center the existing floating dock. Keep its icons, size, styling, tooltip and
  accessibility behavior. Do not add a separate action button.
- Swipe left/right through the same role-dependent tabs while keeping bottom
  navigation available. Both paths share the selected tab and `PageController`.
- Dock taps retain immediate tab switching; swipe settling uses Flutter's page
  physics with mass 0.5, stiffness 200, and damping 18. Reduced motion uses the
  framework's standard non-bouncy physics and zero-duration dock animations.
- Keep visited screens alive so scroll/form state survives tab changes. Disable
  offscreen tickers and keep Home's existing active-tab signal synchronized.
- Preserve Profile when gaining/losing Admin changes its index. If access to the
  currently selected Admin page is removed, return to Home. Stale dock callbacks
  must not jump beyond the new role's page count.
- This task does not redesign Home, History, Admin or Profile content, or change
  authentication, backend integrations, upload logic, packages or global themes.

Navigation regression tests cover tap/swipe synchronization, rapid taps,
interrupted drags, vertical scrolling, retained page/scroll state, admin refresh,
role changes, RTL, reduced motion and dock centering. Only the two dock golden
baselines change; the Home/History golden baselines must remain unchanged.

Implementation reference: [Flutter PageView API](https://api.flutter.dev/flutter/widgets/PageView-class.html).

Verification: 56 Flutter tests pass; `flutter analyze --no-pub` reports no issues.
The untouched private entrypoint's Dart bundle also compiles. The branch is based
on current `main` after PR #17 was merged, preserving its newer retention fix.
No backend deployment or live settings changes were performed for navigation.

A new public ARM64 release APK from navigation source commit `c16b968` replaces
the earlier artifact at the same local path listed above (approximately 20.1 MB).
Its pager and restored-summary markers are present, private integration markers
are absent, and private source hashes remain unchanged.
SHA-256: `8078CF193748841153FCD568145C0C9BB8F605D49927B4830F505C988997C194`.
Signing/application-ID limitations are unchanged. Actual phone gesture feel was
not verified here; automated touch and state-preservation tests were run.

## Profile Media And Typography (2026-11-10)

- The user approved common profile image formats, smaller compact icons, and a
  typography refresh using the three newly installed design skills. Keep the
  logo, palette, screen layouts, navigation, Home and History summaries intact.
- Avatar/cover selection no longer requests resizing or compression, preserving
  animated GIF/WebP bytes. Public uploads identify JPEG, PNG, GIF, WebP and BMP
  from bytes, assign matching MIME types/extensions, and retain the 2 MB limit.
  Unsupported/oversized selections show useful errors without replacing the
  previous image. The legacy local-only preference flow remains unchanged.
- The profile-media format migration was applied to the configured hosted
  project and read back successfully. Both image buckets remain private and
  limited to 2 MB; attendance-evidence still allows only JPEG/PNG. Existing RLS,
  storage ownership paths and upload cleanup are unchanged.
- Compact camera/remove icons are 16-18dp, inline edit and chevrons 20dp, and
  notification thumb icons 18dp. Existing interactive hit areas stay intact.
- Profile/Settings/Privacy use bundled DM Sans with natural line spacing and
  zero letter spacing. Shared type helpers retain their original Inter styles
  outside that scoped theme, preserving Home/History/Admin typography.
- DM Sans has no tabular numerals. Attendance counters deliberately keep Inter
  with tabular figures; do not replace them with DM Sans. The font audits pass
  English base coverage/licensing and the data font's tabular-number gate.
  Both fonts have a heuristic I/l similarity warning. DM Sans lacks the optional
  English auxiliary character U+02BB; system fallback remains available. WOFF2
  size estimation was skipped because it is not an app-format requirement.
- The unmodified DM Sans asset and OFL license are under assets/fonts. Font
  source/provenance is recorded there. No new launcher icon was requested or
  generated; icon-skill guidance was used for small-size clarity only.
- Added regression tests for signatures, upload MIME/bytes/path ownership,
  animated frames, cancellation, invalid input, preview restrictions, legacy
  local media, compact icon hit areas, scoped fonts and tabular counter widths.
  Profile and Settings have updated light/dark reference images; Home/History
  golden baselines must remain unchanged.
- No real-account photo was uploaded, no APK was rebuilt, and no Git push was
  performed for this follow-up. Owner-only source hashes remain unchanged.
- Final verification: all 68 Flutter tests pass, analyzer reports no issues,
  isolated migration/RLS tests pass, and the hosted bucket metadata is verified.

## Profile Release APK And Push (2026-11-10)

The user subsequently approved committing, pushing, and rebuilding. Public source
commit `919f66d` was pushed to `codex/centered-swipe-navigation` and PR #18 was
updated. The PR remains open; `main` was not merged.

The updated public ARM64 release APK replaces the earlier artifact at the same
isolated-build path listed above. Size: 21,186,927 bytes (approximately 20.2 MB).
SHA-256: `9029DD7A740F7340472D9D5FB2BDFEB0C44449D236982BC2C7490E85626A7E01`.

The public-only copy exactly matches the committed Dart sources, assets and
dependency files. Packaged image-format/navigation markers are present, and
private-service markers are absent. The bundled DM Sans font matches the source
asset byte-for-byte. Both owner-only source hashes remain unchanged.

The build succeeds with existing Gradle/AGP/Kotlin future-compatibility warnings;
this task does not upgrade that toolchain. Existing debug signing and the shared
application ID remain unchanged, so installing this public APK can replace the
private app. No physical-device upload test or GitHub APK release was performed.

## Admin Check-in Logs Sheet (2026-11-10)

The user explicitly requested a modal bottom sheet instead of the separate
employee Check-in Logs page. Do not redesign or restructure the Admin dashboard.

- Only the public employee log action in EmployeeCard changes. The legacy
  employee attendance/totals sheet, filters, dashboard layout, attendance window,
  and evidence screen remain unchanged.
- employee_check_ins_sheet.dart owns this specific modal and loads the same
  backend history with the same employee ID. No API, authorization, schema,
  evidence retention, or private-service behavior changes.
- The modal retains Material's barrier/focus/drag behavior and uses a
  DraggableScrollableSheet with its supplied scroll controller. Logs are lazy
  rows grouped by date. Native scrolling and resizing share one gesture flow;
  the header and close action stay reachable while scrolling.
- Entrance/exit use critically damped spring simulations via the sheet route.
  Material still handles drag/fling dismissal; reduced motion has zero-duration
  transitions. The supplied non-scrolling spring-route example was deliberately
  not pasted over a growing list.
- Use existing DM Sans for sheet text, Inter tabular figures for times, and
  semantic Tabler icons sized 18-20dp. Refresh/close have explicit 48dp hit areas.
  The sheet is capped at 560dp on wide screens. Large text can wrap the title.
- Loading, refresh, retry and empty states remain inside the modal. A log opens
  the existing evidence page; Back returns to the same sheet without re-fetching.
  Date headings and evidence buttons have separate accessible semantics.
- The obsolete EmployeeCheckInsScreen wrapper was removed from
  attendance_evidence_screen.dart; AttendanceEvidenceScreen itself is unchanged.
- Ten focused tests cover modal vs page routing, both themes, 320dp/2x text,
  scrolling/resize, all dismissal paths, pending requests, refresh/retry/empty
  states, evidence return navigation, semantics, RTL/reduced motion, and legacy
  totals. Only two new sheet reference images were added; do not regenerate
  existing Home/History/navigation/profile references for this change.
- This follow-up does not build another APK or push/merge Git changes. Actual
  phone gesture feel remains unverified. All 78 Flutter tests pass and analyzer
  reports no issues. Existing reference images and private source hashes are
  unchanged; the two new sheet images were visually inspected.

Implementation references:
[Flutter DraggableScrollableSheet](https://api.flutter.dev/flutter/widgets/DraggableScrollableSheet-class.html)
and [TransitionRoute.createSimulation](https://api.flutter.dev/flutter/widgets/TransitionRoute/createSimulation.html).

## Petrol And Graphite Palette (2026-11-10)

The user approved applying the researched Petrol + Graphite palette. This is a
color-only update to the shared theme, not permission to redesign any screen.
Existing typography, geometry, Home summaries, History overview, navigation,
Admin structure, and the new Check-in Logs modal are preserved.

- app_theme.dart owns the palette. Light mode uses primary #167D8D, selected
  container #DFF1F3, page background #F7F9FA, white surfaces, body #202326 and
  secondary text #5D6368. Dark mode uses primary #67D5E5 with #102B31 ink,
  selected container #16343A, page #141719, surface #1F2327, body #F1F3F5 and
  secondary text #ADB5BD. Container and border roles use neutral graphite steps.
- Page Scaffolds and app bars in Home, History, Admin, Profile, Privacy,
  Notifications, Login and Splash now inherit the theme background. The shared
  Settings layout and navigation footer use that same background. Sheets and
  dialogs retain their surface roles. No layout or interaction changes.
- The dock's selected fill uses primaryContainer. Avatar initials use the
  primaryContainer/onPrimaryContainer pair across Home, Profile and employee
  cards/sheets. The existing fallback profile banner uses deep petrol rather
  than navy. Old public color constant names remain available for compatibility.
- Small text actions use the darker petrol ink in light mode, rather than the
  main fill color on tinted surfaces. Light card fill is #F0F3F5 so the unchanged
  green attendance text still meets 4.5:1 on the base card. The original green,
  red and amber attendance colors are unchanged in both modes.
- app_theme_test.dart adds six tests covering exact palette roles, text contrast
  pairs and unchanged attendance colors with base-surface contrast. The login
  widget test now checks its rendered Material background when toggling themes,
  instead of requiring an explicit Scaffold color override.
- User approval supersedes earlier color-baseline restrictions for this task:
  14 light/dark reference images cover Home summary, History, dock, Login,
  Profile, Settings and Check-in Logs. Only palette-driven appearance changed;
  existing layout, scaling, state and navigation assertions remain in force.
- All 84 Flutter tests pass and analyzer reports no issues. Light/dark renders
  were visually inspected. The private entrypoint and service retain their
  previous SHA-256 hashes. No API,
  provider, storage, dependency, authentication or backend settings changed.
- This update remains local on the existing branch. No commit, push or APK
  rebuild was requested. Actual-device appearance/upload testing was not done.

### Requested APK Follow-up

The user then requested an APK. Built one public ARM64 release from the current
working sources, including the palette and Check-in Logs sheet. It replaces the
previous APK at the isolated-build path above: 21,252,463 bytes, SHA-256
`128D017343BACA88ACEC948331F1C0168727EA8297EF79197414CCA8A25DE4C7`.
The source copy excludes both private Dart files. Its package root and current
theme hash were verified; the packaged new-sheet marker and bundled font are
present, and private integration markers are absent. Owner-only hashes remain
unchanged. No commit or push was performed. Existing signing/application-ID
limitations still apply, and physical-device testing remains outstanding.

## Evidence Addresses And Login (2026-11-11)

The user explicitly approved adding readable evidence locations and redesigning
Login, with the supplied parent-folder block-analysis.md as reference. Details,
package comparison, modified-file map and historical-address storage decision
are recorded in [evidence-location-and-login.md](evidence-location-and-login.md).

- Address lookup is isolated from check-in verification/submission and resolves
  only the evidence endpoint's saved coordinates. Existing evidence fields and
  strings are retained. No backend/schema/private-service changes were made.
- Native geocoding uses a bounded, account-scoped memory cache and serialized
  requests with UI timeouts and fallback/retry. Addresses are not persisted or
  promoted to verified historical evidence; a server snapshot is a future task.
- Shared tokens reuse bundled DM Sans, the approved palette and Tabler icons.
  Login has consistent fields, keyboard/autofill, password visibility and short
  reduced-motion-aware transitions. Authentication/validation behavior remains.
- Spring press feedback is local to controls, with unchanged layout/hit areas.
  The existing page spring values and synchronized navigation are preserved.
- Fixed the existing evidence Retry callback returning a Future from setState.
- All 110 tests pass. Only the two existing Login reference images were updated;
  four new company-Login/evidence references were added. All 12 non-Login
  reference images still match the prior palette build. Private hashes match.
- Final flutter analyze --no-pub reports no issues.
- Changes remain local. No live records or backend settings were changed, and
  no real-device upload/geocoding or iOS build has been verified.
- Public ARM64 release compilation succeeds with the compatible geocoding
  adapter. The existing isolated APK was replaced (approximately 20.4 MB).
  New address/Login markers and the bundled font are packaged; private and
  fixture markers are absent. The exact checksum and signing limitations are
  recorded in the implementation notes. No commit or push was performed.

## Review Follow-up (2026-11-11)

The initial UI/location work was published to PR #18 as c4e7d65. The user then
provided four low-risk review findings; all four were verified against the code.

- EditProfileSheet now wraps its content with ProfileUi.themeOf and an inner
  Builder. Helper text, fields, errors and buttons inherit the same profile font;
  save/validation/navigation behavior is unchanged.
- Profile footer labels use opaque onSurfaceVariant. This fixes the contrast
  loss caused by their own 70% alpha without changing the shared palette. Tests
  verify both footer labels exceed 4.5:1 in light and dark themes.
- Invalid evidence coordinates have a specific message. Original latitude and
  longitude strings remain visible, and invalid values do not call a geocoder.
- Address lookup uses the device's primary preferred locale, independently of
  the app's English-only UI fallback. A WidgetsBindingObserver reloads when that
  primary locale changes and is removed on disposal. English is only the
  fallback when the platform supplies no preferred locale.
- Existing locale-keyed caching and in-flight deduplication are retained. Tests
  cover Urdu/French preferences, unchanged primary preferences, cached locale
  restoration, stale in-flight results and listener disposal.
- All 119 Flutter tests pass, including nine new regression cases. No golden
  images were regenerated. Private hashes and unrelated notes are unchanged.
- Final flutter analyze --no-pub reports no issues.
- These follow-up changes remain local. No APK rebuild, commit/push, live
  backend change, real-device test or CodeRabbit CLI review was performed.

## Review Publication And Rebuilt APK (2026-11-11)

The user subsequently requested completing publication, APK rebuild and the
optional CLI review. Review-fix source 4adbc47 was pushed to the existing PR #18;
main was not merged. All four original review threads are resolved, with a
consumer-side contrast explanation recorded for the footer finding.

The expired CodeRabbit CLI session was renewed through user-completed browser
authentication. Review ran in a shallow public-only checkout, comparing 4adbc47
to c4e7d65. It completed successfully with zero findings across the six changed
public files. No ignored private source, API notes or unrelated local notes were
available in that checkout. No additional review credits were explicitly enabled.
The GitHub bot's automatic check was separately neutral/skipped because of a
service rate limit; no check configuration was changed or bypassed.

The existing public ARM64 release APK was rebuilt from the pushed fixes and
replaced at the same isolated-build path. Size: 21,400,859 bytes. SHA-256:
`08096EFBF755A6284953A6A44F7E09846A13EB5F98C9253CB50A0637D2F9FD6E`.
Public sources matched the working files. The packaged invalid-coordinate fix,
other current UI markers and bundled font are present; private integration and
fixture-address markers are absent. Both private source hashes are unchanged.

The source retains the verified 119 passing tests and clean analyzer result.
Existing test signing, shared application ID and Gradle/AGP/Kotlin warnings
remain. Physical-device and iOS testing are still outstanding. The APK is local,
ignored and not uploaded as a GitHub release asset.

## Attendance Identity Footer

Settings and the Flutter splash share the installed version, Attendance mark,
and "Crafted by Umer Jamshaid" credit with the bundled portrait. The version
comes from package metadata. The existing native launch configuration and
session routing are unchanged in this checkpoint.

## Native Startup and Release Notes

- The public entrypoint holds the OS splash while initializing and restoring the
  launch route and theme. It releases after the selected screen lays out. The
  startup hold is bounded (8 seconds to initialize, 12 seconds to resolve
  routing); either failure can show the app's restart message. There is no
  second branded Flutter splash or extra delay to fetch attendance history.
- Recreate Android/iOS native assets with `dart run flutter_native_splash:create`
  after changing `flutter_native_splash.yaml`. The same Attendance mark fits both
  backgrounds; Android 12+ uses the 960px canvas with the mark centered. The
  native splash follows the system theme, so an explicit opposite Flutter
  theme can still change the color when the app opens.
- Settings keeps the installed build and portrait credit, plus an offline
  What's New page keyed to the installed version. Add new entries in
  `lib/screens/profile/whats_new_screen.dart` when publishing a new version.
- Profile and office images retain their existing viewer/office cache scopes.
  Synchronous decoded hits paint immediately; the first cold frame fades in
  unless motion is disabled. Startup exceptions use redacted Flutter diagnostics
  only; no remote error-reporting destination has been added.
- Phone check: cold-launch from the app icon on Android 12+ and iOS, in system
  light and dark. Check the status bar, the first login/home/recovery route, and
  the failure screen. An iOS simulator or device is needed for native iOS QA.

## Olive and Gold

- The shared light and dark themes now use olive and soft gold accents. Present
  and absent keep their green and red meanings. Native splash colors match the
  new light and dark scaffold colors; regenerate with the same splash command.
- Settings and Profile share the installed version, portrait, and handwritten
  maker credit. Nanum Pen Script is bundled under its original OFL license.
- Appearance has a light/dark preview that does not change the saved theme.
  Office-logo-derived color is confined to the avatar rim in the switcher and
  reuses the existing office-scoped image provider.

## Combined APK Source

- Use `codex/combined-attendance-test` for the APK that combines the native
  splash, olive and gold theme, shared maker credit, and public sign-in with the
  Portal Labs prototype features from `codex/profile-gauge-bloom`.
- Profile includes the animated Score Gauge, Bloom banner color picker,
  inline banner removal, tag selection and the role-based Admin chip. History
  has the date subgroups; employee search and Reveal & Copy remain available.
- The shareable APK uses an existing Tabler shield in the Admin chip. The
  original Discord artwork stays in the local prototype checkout.
- Use the public entrypoint and the project's publishable Auth configuration
  when building an APK with company sign-in. A build without the two Supabase
  defines intentionally offers demo only.

## App Mark and Startup Alerts

- The punched timecard symbol is under `assets/logos/attendance-symbol.png`.
  The emerald launcher tile is set in Android's `ic_launcher_background.xml`
  and shared by the export script.
  On Windows, `./tool/export_app_icon.ps1` regenerates the Android and iOS
  launcher icons and the two native splash inputs. Then run
  `dart run flutter_native_splash:create` to regenerate native splash resources.
- Startup failures still render a restart screen and release the splash before
  reporting. A build can opt in with
  `--dart-define=ATTENDANCE_STARTUP_REPORT_URL=https://your-receiver.example/startup`.
  The receiver gets one best-effort JSON POST per failed launch: event,
  category, platform, and installed version/build when available.
- Use an HTTPS receiver you control. Validate the expected fields and rate-limit
  it. Any Telegram or Slack credential must stay on the receiver, not in the
  Flutter build. No stack traces, account identifiers, credentials, or
  attendance data are sent. Without the define, reporting stays local.

## Color Palettes

- Settings > Theme lets users choose Olive & Gold, Tide, Iris, or Graphite
  separately from System, Light, or Dark. Older installs keep their saved
  brightness and default to Olive & Gold. The preview sheet uses the selected
  palette and does not save its light/dark preview toggle.
- Native splash still uses the original system-light/system-dark backgrounds.
  Flutter applies any alternate palette when the first screen opens.

## 1.1.1 Patch Handoff (2026-11-25)

- Preserve the existing Home and History summaries. This patch brings
  navigation insets, offline startup, Profile and Admin refinements into the
  public app. The [changelog](../CHANGELOG.md) and bundled What's New notes
  describe the user-visible changes.
- Employee Management shows a rate-limit sheet only for Auth's email limit.
  Keep the form intact. The Portal Labs flip counter tracks confirmed sends
  from the current account on this device. The flip digits sit inside an
  animated seconds dial and a separate rolling-hour progress arc. The sheet
  opens after the second send in the rolling hour and is accessible after one.
  Its timer
  removes sends from that window, not from Supabase's shared quota. Do not
  count office codes, existing-user links, or unconfirmed/old server responses.
- The Profile gauge keeps Portal Labs' animated arc and digits, but paints its
  tip at the real percentage using the same spring. Preserve the reduced-motion
  value and do not show a tip for unavailable totals.
- Profile avatars and office logos decode at the displayed width times device
  density. Roster, roles and Logs use a shared 48dp decode size at that density
  so they can reuse the same decoded avatar. Keep GIF originals in the private
  cache and preserve full-resolution check-in evidence. This does not shrink
  network transfers.
- Startup already handles initialization errors and timeouts, releases the
  native splash, and shows a recovery screen. The optional redacted reporter
  stays off unless a controlled HTTPS destination is supplied at build time.
- Shipping source does not apply hosted Supabase changes. The invitation
  counter and dedicated rate-limit response need the updated
  `manage-employees` Edge Function. Live Admin check-in alerts need the
  `20261124184001_office_check_in_realtime.sql` migration. Validate each
  against a disposable environment before any separately approved deployment.
- The local Android 1.1.1 build 4028 predates the live invite counter, gauge tip,
  and density update. Rebuild from the combined source before handing it to
  testers; do not upload the older APK as if it contained this patch.
- To capture the real dark invite sheet with fictional data, run
  `flutter test --update-goldens --dart-define=ATTENDANCE_INVITE_PREVIEW=<absolute-png-path> test/office_code_screen_test.dart --plain-name "the second confirmed send opens recent email activity"`.
  Keep this time-dependent preview and generated test failure images out of Git.
- Verification: 327 Flutter tests, 18 Edge Function tests, and the isolated
  PGlite migration/RLS suite passed. Flutter analysis reported the existing
  screenshot-tool mock warnings and one existing constructor style lint.

## Replay And Support Prototype (2026-11-25)

- The History app bar opens Check-in Replay when history is available. The
  sheet snapshots the existing office-local records and browses calendar days
  with swipe or arrow buttons. Empty days are unrecorded, not inferred
  absences. It leaves the History overview, pinned groups and data fetching
  intact. Portal Labs' flip counter rolls the date in the navigation direction.
- Settings' Support section links to the GitHub project and opens editable
  email drafts for feature suggestions, issue reports and app feedback. The
  published Portal Labs FeedbackInteraction selects a local rating with Undo.
  No sender, office, device or attendance details are attached automatically;
  the app does not send, post, star, or donate on the user's behalf.
- The type roles follow the reference: Google Sans body, Unbounded headings,
  Google Sans Code values and the existing Nanum Pen Script signature. Only
  the new surfaces and the shared version footer change. No BunPod source or
  assets were copied. Google Sans is the Android variable font from the
  [official v14.000 release](https://github.com/googlefonts/googlesans/releases/tag/v14.000).
  Unbounded and Google Sans Code come from Google Fonts revision
  `aa235c2ef8d678e6f1d4797d1514fccfbe160c18`. Their OFL notices ship beside the
  fonts and appear in app licenses.
- Reduced motion uses plain dates and standard thumbs controls. No new
  dependencies, email service or Supabase deployment are needed for this work.

## Shared Typography Pass (2026-11-25)

- Google Sans is now the offline UI face in `AppTypography`. Body text
  follows the 16/22 and 14/20 size/line-height roles; compact captions stay
  at 12 or 13 logical pixels. Titles, controls, text fields and helper
  messages remain distinct roles. Do not disable device text scaling.
- Use Inter with tabular figures for clocks and attendance metrics, Google
  Sans Code for invite codes and version/build metadata, Unbounded for short
  expressive headings, and Nanum Pen Script only for the maker signature.
  The previously approved Office Switch sheet keeps its Office Inter face.
- Fonts remain bundled with their existing licenses. No typography change
  adds a network fetch, changes the color palette, or collects feedback.
- References: [Flutter TextTheme](https://api.flutter.dev/flutter/material/TextTheme-class.html),
  [Material type roles](https://developer.android.com/codelabs/m3-design-theming),
  and [Flutter large-font support](https://docs.flutter.dev/ui/accessibility/ui-design-and-styling).

## Privacy and Security

- Open Settings > Account & security > Privacy & security. Camera and
  location status are read here and refreshed on resume. Opening the page
  does not request either permission. Use Open system settings to change them.
- Keep the policy answers readable offline. Evidence retention is set by
  the office plan, not a universal 90-day promise.

## History Calendar and Statistics

- Choose a day from the timeline or month calendar. Tap the selected day
  again or use All dates to return to the full timeline. The day keys use
  office dates. A calendar dot means there is a record, not a scheduled shift.
- History and Admin use neutral checkmarks rather than repeating a green
  Present label. A missing check-in is distinct from a recorded absence.
- Statistics uses `fl_chart` for the weekly bars and monthly ring. Tap a day
  to inspect both counts, including zeroes. Changing weeks clears the selection.
  Each pair compares check-ins on the same
  weekday in two consecutive weeks, starting Monday. Multiple check-ins count
  separately here; the overview still uses the provider's recorded-day totals.
  Empty dates are not absences. Use the clock in the sheet for Check-in Replay.
- Buzz is the fallback palette, not an override for saved preferences.
  Portal Labs 0.38 hardcodes white ticks; the profile gauge draws its own
  contrasting marks over the same arc.
- A failed health probe is retried but doesn't lock the app. A link-loss
  event is rechecked after 400 ms to avoid flashing offline during handoffs.
  Concurrent requests share a check. Retries are staggered and capped at
  30 seconds. A successful retry refreshes the signed-in office without
  retrying the original write.
- Reopening History uses the last successful read for at most two minutes
  within the same office day. This includes empty results. Pull to refresh
  bypasses the freshness window; the cache stays in the office provider.

## Afterglow Sign-in

- Sign-in stays dark and full-bleed without changing the user's theme after
  sign-in. The native splash and launch gate are unchanged.
- The signed animation and reduced-motion still share a silver/blue Buzz
  color filter. The editable six-second design in `tool/rive/afterglow` is
  a separate CLI project, not the bundled binary. Preview it locally with
  `rive tool/rive/afterglow --screenshot --advance=2`. Before replacing the
  signed asset, export it locally, check the artboard name (the script project
  uses `main`), remove the warm-to-blue filter, match the still, and test the
  native runtime at normal speed. Do not use the old warm shader extraction
  script on the new project.
- Android and iOS load the Afterglow artboard in `assets/rive/afterglow.riv`
  with Rive 0.15.0-dev.6, the native renderer and display-resolution texture.
  The script ticks at 1.75x while visible, even after the timeline settles.
  The MP4 is not bundled. The still remains for loading, reduced motion,
  renderer unavailability and other platforms.
- Test on a phone: watch motion beyond 10 seconds, open and dismiss the
  keyboard, cover the route and resume from background. Widget goldens cover
  the still only. If grain looks blocky, check the authored GPU canvas size
  separately from Flutter's output texture.
- The old arc shader remains on Check-in and Profile. No custom sign-in
  shader is registered in Flutter.

## Check-in And Profile Shader Trial

- Both accents use the bundled `shaders/arc_sheen.frag`. The Home sweep plays
  only on a new confirmed submission, not when loading existing attendance.
  The Profile sheen follows the same spring as the Portal gauge marker and
  fades before it settles. Neither changes the layout, data or check-in flow.
- The original pulse, press and gauge remain in place when shaders cannot
  load. Reduced motion skips both effects; inactive Home tabs stop the
  confirmation sweep without replaying it on return.
- Run `flutter test test/arc_sheen_test.dart test/attendance_button_test.dart
  test/profile_gauge_bloom_test.dart`. The shader test samples actual rendered
  pixels. Physical Android frame pacing remains a separate check.

## Support Composer And Banner Decode (2026-11-27)

- Help Centre, maker credits and Support drafts share `openSupportEmail`.
  `flutter_email_sender` uses the in-app Apple Mail composer when configured;
  Android opens an email app or chooser. Cancelling is not a failure and no
  feedback is sent or stored by Attendance. The address and draft can still
  be copied when no composer opens.
- Banners now pass their layout width times device pixel ratio to the existing
  decoded-image cache. Avatar and office logo sizing was already adaptive.
  Signed URL refresh, original GIF files and full-resolution evidence are
  unchanged. There is no swipable photo gallery in this build, so there is no
  image prefetch on tab swipes or for unopened evidence.

## Replacement For PR #28

- Use current `main` as the base. It already has office invite codes, email
  verification, employee discovery, the profile gauge and banner controls, and
  native startup. Do not replay the old Flutter splash or the Discord artwork
  from the prototype branch.
- The support entry point follows [Flutter Pro Design's native composer
  pattern](https://flutterpro.design/details/in-app-email-composer) using
  Attendance's existing mail helper and copy fallback. Android hands the draft
  to the chosen mail app; the in-app Apple Mail UI still needs a device test.
- Admin check-in alerts now render above foreground routes. The private Realtime
  migration and invitation feedback function were already deployed separately.
  No SMTP settings or email quotas changed. Verify a second user's check-in
  reaches an admin on Settings without a manual refresh.
- Password recovery keeps link support and offers the one-time email code on
  the next screen. Verify both methods with separate emails on a phone.
- ARM64 test build 4031 uses the same debug signing certificate as build 4030.
  Keep it off public release channels until production signing and secure
  session storage/backup handling are addressed.
