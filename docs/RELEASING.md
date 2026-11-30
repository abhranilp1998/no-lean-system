# Release versioning and safe upgrades

`pubspec.yaml` is the authoritative app version:
`MAJOR.MINOR.PATCH[-PRERELEASE]+BUILD` (for example,
`1.8.0-beta.1+22700`).
Android inherits the public `versionName` and integer `versionCode` from Flutter.
Settings already displays both as `VERSION 1.1.0 (3)`, for example; Android App
Info may only display the public version. Never infer the build from App Info.

Use patch releases for fixes, minor releases for compatible functionality, and
major releases for deliberate product compatibility changes. Increase BUILD for
every distributed APK, including rebuilds and test releases using this package.
Do not derive it from commit count or restart numbering on a new branch.

The installed 1.8 beta uses recovery state **18** and backup format **13**.
The app version, `RecoveryController.stateVersion`, and
`BackupService.currentBackupVersion` are separate contracts.
A UI fix does not require a data migration. Change a schema version only when
its stored format changes, with explicit migrations and round-trip fixtures.

## Preparing a release

1. Fetch the current main branch and all release tags:

   ```sh
   git fetch origin main --tags
   ```

2. Check the highest build actually distributed, including APKs sent outside
   GitHub. The original repository used `1.0.0+1` and had no release tags at the
   time this scheme was introduced. Untracked APKs can have overridden build
   numbers, so inspect them before allocating the next release. An existing APK
   can be inspected with Android build tools:

   ```sh
   aapt dump badging previous.apk
   apksigner verify --print-certs previous.apk
   ```

   Inspect the actual APK code as well as the pubspec build. Flutter's
   `--split-per-abi` adds ABI offsets: build 4 produces 1004 (ARMv7), 2004
   (ARM64) and 4004 (x86_64); the universal APK has code 4. A future universal
   or debug APK with source build 5 cannot update a package installed at 2004.
   Prefer universal APKs for local update/debug continuity, or allocate a source
   build above the installed code before switching layouts. Preview is a
   separate package with independent ordering/signing.

3. On the release PR branch, prepare a version. The tool reads the immutable
   `pubspec.yaml` at **every `v*` tag**, including older buildless names such as
   `v1.6.1-companion` and `v1.8.0-beta.1`. Canonical tags containing `+BUILD`
   must agree with their source. An unreadable/mismatched tag stops allocation.
   Pass the highest actual distributed APK code, including ABI offsets and any
   manual overrides, to both allocation and checking:

   ```sh
   dart tool/release_version.dart bump prerelease --highest-distributed-build=26700
   dart tool/release_version.dart check --base-ref=origin/main --highest-distributed-build=26700
   ```

   Here `26700` is an **example conservative reservation floor**: beta source
   code 22700 plus the largest documented split-ABI offset 4000. It is not an
   inspected phone/APK value. Replace it with a higher code if the actual
   distribution inventory requires one. Git cannot discover APKs distributed
   outside its tagged source or their manually overridden version codes.

   `prerelease` increments `beta.1` to `beta.2`; `build` retains that public
   name; `release` promotes a prerelease to its stable core (beta → 1.8.0).
   `patch`, `minor` and `major` select the next stable version. Public versions
   follow SemVer prerelease ordering; every selected build must also increase.
   A source-only check without the distributed-code flag is not approval to
   distribute an APK. Do not pass ad-hoc `--build-name` or `--build-number`
   overrides to a release build; they detach the APK from its reviewed version.

4. Run analysis, tests, Android builds, and the upgrade checks below. Review and
   merge the PR. The version command validates numbering; it does not establish
   that an app is safe to release.

   Run Flutter tests and Android builds sequentially. After tests, use the normal
   `flutter build apk --release` command, including its dependency refresh. On
   Flutter 3.47.2, a release build with `--no-pub` can retain the generated
   `integration_test` registration even though release Gradle excludes that dev
   plugin, causing Java compilation to fail. Regenerate through Flutter rather
   than editing `GeneratedPluginRegistrant.java` by hand.

5. On the clean main commit that passed review and migration/reload tests, create
   the annotated source tag. A source tag identifies code; distribution still
   requires the device upgrade checks below:

   ```sh
   dart tool/release_version.dart tag
   dart tool/release_version.dart check --tag=v1.1.0+3
   ```

   Substitute the actual tag. The tool rejects dirty checkouts, other branches,
   duplicate releases, decreasing versions, and reused build numbers. It never
   force-moves a tag or pushes. After source validation, push only the exact tag:

   ```sh
   git push origin v1.1.0+3
   ```

   Keep the APK SHA-256, signing-certificate SHA-256, Git commit, app/build
   versions, schema versions, and upgrade-test result with the release notes.
   Corrections receive a new build and tag; existing tags are immutable.

## Preserving installed user data

Keep `com.nolean.no_lean`, the installed app's compatible signing identity,
`FlutterSharedPreferences` / `recovery_state`, secure-storage namespaces, and
the `NoLeanWidgetProvider` class stable. Before distribution, compare the new
APK's certificate with an APK users already installed. The current Gradle
release configuration uses the local debug key: a different machine's debug key
is not automatically compatible. Do not simply replace it with a new production
key for existing users. Plan a supported signing transition separately.

An update must install over the previous app. Uninstalling, clearing app storage,
or changing the application ID is not an upgrade strategy. Android cloud backup
and device transfer are disabled for recovery data in this PR.

Test on a disposable emulator/device populated with synthetic legacy data:

- Install the previous signed APK; create cravings, pledges, relapse days, SOS
  sessions, a PIN, and customized settings; add its widget.
- Install the candidate with `adb install -r candidate.apk`, without uninstall,
  downgrade flags, or clearing storage.
- Open from launcher and existing widget, with the process stopped and running.
- Compare event counts, IDs, known dates, PIN behavior, settings, and counters.
- Test two or more relapses on the same day and during cooldown; restart between
  writes and reopen from the widget.
- Test rejected data, read/write failure, and future schema versions. Preserve
  the original state; an unsupported version must not be replaced with defaults.

Rollback means a corrective release with a higher BUILD that can still read the
newest stored schema. Installing an old binary that interprets newer state as
corrupt can erase active history.

## State version 18 and backup version 13

The beta's v18/v13 readers must remain present in every corrective release.
Versions 14–18 add personal letters/widget preferences, companion state,
data corrections and sealed personal notes. Missing newer optional fields take
safe defaults; every older supported state/backup still needs migration and
round-trip tests. Never replace the installed beta with the older main readers.
The following paragraphs describe the original file-storage transition and
the v2–v13/v1–v8 contracts that later readers continue to accept.

The app now commits history to `recovery/current.json` in application support
storage using a flushed, verified temporary file and rename. `previous.json`
holds the previous commit, and immutable `preserved-*.json` migration snapshots
retain source records. The original `recovery_state` preference is retained
(plaintext legacy PIN is removed only after secure migration); it is read only
when no current file exists. A damaged current file never silently falls back
to stale preferences. Do not ship a corrective binary that reads only the old
preference: that would hide records written after this migration.

Versions 2–5 preserve clean/relapse dates as day summaries and the actual last
pledge timestamp. A day summary explicitly lacks an occurrence count/time.
Version 6 preserves all event IDs and repairs available legacy day facts from
its saved backup. Previously synthesized v6 events without provenance are kept;
the app cannot safely distinguish them from real events and delete them.

State v8–v13 adds app-level protection, zones, privacy, zone history, structured
dose/cost/stress/rechecks and device-specific app locking. Explicit migrations
retain records; optional preference errors do not erase valid history.

Legacy quantity conversion keeps original text and only derives explicit ml/L
volumes or tablet/drink counts. A bottle-only note has no recorded historical
size, so it stays text; neither today's preference nor the 100 ml default fills
that gap. Existing structured bottle volumes remain unchanged.

Backup v3 supports day summaries; v4–v8 adds zones and newer event types.
Imports accept event backups v1–v8 and legacy state/export JSON v2–v13.
Imports merge by event ID and authenticate when the relapse lock is enabled.
Preferences remain opt-in and cannot disable the lock, restore the app-lock
policy, enable location or change local privacy settings.
Startup recovery exports a sanitized bundle of readable current/preserved copies
for manual recovery; a bundle is not an automatic instruction to replace current
history. Unreadable originals stay on the device.

For an unsupported schema, install a compatible higher-build corrective app.
Never force a downgrade. For corrupted current data, export readable copies,
investigate the saved originals, and prepare a reviewed recovery migration.

## Platform references

- [Android app version ordering](https://developer.android.com/studio/publish/versioning)
- [Flutter Android release version configuration](https://docs.flutter.dev/deployment/android#update-the-apps-version-number)
- [Android signing and update identity](https://developer.android.com/studio/publish/app-signing)
