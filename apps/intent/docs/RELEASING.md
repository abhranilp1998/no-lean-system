# Intent GitHub sideload releases

## Independent release identity

- Android package: `dev.abhranilpaul.intent` (never the NO LEAN package).
- Version source: `apps/intent/pubspec.yaml`; current candidate **0.4.0-dev.1+4**.
- Workspace schema: 4; compatible readers for Intent v1, v2, v3 and v4.
- Tags: `intent-v0.4.0-dev.1+4` style, so root `v*` release tools do not treat
  Intent releases as NO LEAN releases. Root version tooling is not for Intent.
- Use universal APKs initially; inspect actual APK codes before allocating any
  future build, especially after split-ABI distribution.

## Build and record

From `apps/intent`, with the configured Flutter 3.47 SDK:

```sh
flutter pub get --offline
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
# Native policy tests, after Flutter has generated its Android inputs:
cd android
./gradlew :app:testDebugUnitTest
cd ..
flutter build apk --release
```

Run tests and Android builds sequentially. The local installed SDK is 3.47.0 /
Dart 3.13.0; record any substitution for the old repository SOP's 3.47.2 patch.
Current Gradle/AGP/Kotlin pins emit future-support warnings; do not hide them
with validation-bypass flags.

For each candidate inspect with Android build tools:

```sh
aapt dump badging build/app/outputs/flutter-apk/app-release.apk
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
shasum -a 256 build/app/outputs/flutter-apk/app-release.apk
```

Record Git commit, public version, actual version code, minimum/target SDK,
APK digest, signer certificate digest, supported schema versions, tests and
specific device results in the release notes.

## Signing and installed updates

The generated configuration still uses the local Android debug key, including
for a release-mode build. A release-mode APK is not evidence of production
signing. Current local Phase 1 previews use certificate SHA-256
`e044c94c7435b155825b4bded3159f21536a6f1823cc1a56e1a33fc2c278432b`.
Compare the actual installed Intent APK certificate before distributing an
update; another machine's debug key can differ.

Decide a protected long-term Intent signing strategy before wider sharing.
Do not replace a key for an existing package and propose uninstall/data clear
as the upgrade path. NO LEAN's key, package and signing setup remain untouched.

On a disposable emulator/device with populated synthetic Intent data:

1. Install the previously distributed Intent APK and create plans.
2. Record IDs, configuration and supported legacy bytes.
3. Verify candidate package/signer and strictly increasing actual build code.
4. Install with `adb install -r candidate.apk`; no uninstall, `-d`, data clear
   or package substitution.
5. Confirm plans/IDs, migration source, sessions, reflections and permissions.
6. Exercise restrictions with two selected test apps; a break permits only one,
   and native expiry reblocks it without Flutter needing to remain foreground.
7. Check schedule-only activation, an already-open app at window start, midnight/
   overnight and timezone changes. Pause/end/break must leave other owners intact;
   skip only one occurrence, and verify the next recurrence resumes normally.
8. Keep location off first (no queries), then opt in through the actual prompt.
   Check fresh/uncertain/unavailable fixes and opt-out cancellation; no check may
   start a session or arm restrictions. Approximate-only phones need coverage.
9. Create/check in/correct a habit; verify tomorrow-effective edits/archive,
   date filters, unknown days and weekly denominator/reflection counts. Confirm
   all earlier records and the immutable v3 source after first v4 mutation.
10. Check process restart, screen-off, revocation, essentials and accessibility.

Once schema 4 has been saved, Phase 1/2/3 cannot read it. A corrective rollback must
be a higher-build release that retains v4 readers, not an old binary downgrade.

## GitHub publication gate

No release is automatically published by implementation/building. When publication
is requested and gates pass, use the separate `intent-v...` tag and a clearly
named Intent APK, checksum and release notes. Start with a **prerelease** for
sideload testing. Include how to enable usage/overlay/notification access, what
works without them, known OEM/background limits, signing identity, data format
changes and open device gates. Never label an untested candidate production-ready.

Store publication, Play declarations and store-specific policy review are a
separate future project. Sideloading does not remove Android runtime limits.
