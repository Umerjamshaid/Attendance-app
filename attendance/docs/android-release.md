# Android Release Notes

## Version 1.1.10

The app version comes from `attendance/pubspec.yaml`. The release is
`1.1.10+8050`; Android build numbers must increase above every build being
updated. Build the universal tester APK with:

```powershell
Set-Location attendance
flutter build apk --release --target-platform=android-arm64,android-x64
```

This produces one APK for ARM64 and x86_64 Android devices. Do not use
`--split-per-abi` when handing out this universal file.

For the ARM64-only tester build, supply the company URL and publishable key
through a private local defines file. The installed Flutter Gradle plugin adds
2000 to the ARM64 split code, so use `--split-per-abi --target-platform=android-arm64
--build-number=6050` for this release. Verify versionCode 8050 in the APK.

## What's New

Startup compares the installed semantic version with the locally saved version.
On an authenticated Home screen after an actual version upgrade, the app opens
What's New once and stores the new version when the sheet is presented. Build
number-only updates do not show it again. Fresh installs seed the current
version without showing an update sheet.

The automatic sheet reads the `### Highlights` section below the exact matching
`## VERSION - YYYY-MM-DD` heading in the bundled `CHANGELOG.md`. This works
offline and avoids waiting for the GitHub API. The Settings release-notes view
can still fetch notes for the installed version and falls back to bundled
highlights. Keep this section short and specific for each release.

## Signing

By default, this project signs the tester APK with the existing Android debug
certificate so it can update compatible Attendance test builds. This is not a
Play Store production signing key.

For a production build, keep a private keystore and `android/key.properties`
outside version control. The properties file needs `storeFile`,
`storePassword`, `keyAlias`, and `keyPassword`. Enable the explicit
production-signing Gradle property for that build:

```powershell
$env:ORG_GRADLE_PROJECT_attendanceProductionSigning = 'true'
flutter build apk --release --target-platform=android-arm64,android-x64
Remove-Item Env:ORG_GRADLE_PROJECT_attendanceProductionSigning
```

The release build fails clearly if production signing is enabled without all
required properties and an existing keystore. Never commit the keystore,
`key.properties`, credentials, generated APKs, or build directories. A
production key must be backed up securely; changing it can prevent in-place
updates.

## Release Checks

Run `flutter analyze`, `flutter test`, and the isolated backend schema tests
before publishing. Verify the APK signature, supported ABIs, package ID,
version name, monotonically increasing build number, and install-over-existing
behavior. A production release also needs a production signing key and
real-device checks for authentication, camera, location, network recovery, and
the target Supabase project.
