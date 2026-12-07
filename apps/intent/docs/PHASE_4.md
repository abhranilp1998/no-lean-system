# Intent Phase 4 delivery

Date: 7 December 2026. Branch: `coral/intent-rehaul-phase-1`, continuing Phase 3
commit `3e8dc77`. Candidate **0.4.0-dev.1+4**, workspace schema **4**. Native
restriction policy remains **2**; native source/permissions are unchanged.

## Delivered scope

Intent now closes its planning loop with explicit habit records, combined
activity and weekly recaps. Focus-session time never automatically becomes habit
success. Each feature has its own usage, source ownership and progress note in
[FEATURE_PROGRESS.md](FEATURE_PROGRESS.md).

- Weekday habit plans, optional intention links, versioned tomorrow-effective
  edits and archive. Previous expectations/records retain their meaning.
- Explicit Done / Partly / Skipped check-ins with optional notes. One current
  record per habit/date. Today and the previous six dates allow corrections;
  removal restores Not logged. Older entries remain readable. No auto streaks,
  background check-ins, new permissions or clinical/productivity inference.
- Combined history with type and all/current/previous-week filters, stable date/
  timestamp ordering, detail/reflection links and 50-at-a-time display.
- Monday–Sunday recaps through today: planned/logged/not-logged habit counts,
  separate outcomes, terminal-session counts/time and reflection sample sizes.
  Active sessions and future habit dates are excluded. These are descriptive
  saved records; missing values remain unknown.
- v1/v2/v3-compatible reading, v4 validation/writes and immutable source copies.
- Current app pictures in both main README files, labeled as synthetic emulator
  examples, plus a convention to refresh pictures with future visible work.

Only Intent source and documentation changed. The repository README's Intent
introduction/pictures are updated; NO LEAN's runtime, native project, dependency
files, assets and tests are byte-identical to `3e8dc77`. Its package, storage and
signing setup were not accessed or changed. No recovery records were imported.

## Decisions and limits

Habits are independent plans; linking an intention is optional and does not alter
its focus profile or restrictions. Creation starts today; all edits/archive start
tomorrow. Archive is confirmed and final; a returning routine can be a new habit.
Up to 100 plans including archived plans are supported. Check-in notes allow
500 characters. No user backup/restore or deletion policy is introduced here.

Habit date and recording timezone remain stored across travel. Session history
and recap use the terminal timestamp in the current device-local zone; a whole
session's saved time is assigned to that date, without speculative midnight
splitting. Calendar-day arithmetic uses UTC date-only values, not local 24-hour
intervals. The device clock is user-controlled. Corrections update history and
recap, which are projections rather than immutable reports/audit logs.

HabitController queues complete actions before refreshing the native clock.
A regression found that concurrent calls could otherwise enter the workspace
queue in reverse order because SessionController coalesces clock refreshes.
The action queue now preserves invocation order. Existing failure-safe file
commits remain the only writer; no database or native history writer is added.

## Automated verification

- **64 Flutter tests passed**: the previous 48 plus 11 domain/controller/repository
  checks and five habit/history/recap widget flows.
- Unique concurrent corrections, remove/reload, old/future/unplanned rejection,
  prospective version/archive preservation, failed-save retry and demo isolation.
- Exact recap denominators, explicit/unknown outcomes, current partial weeks,
  year/DST calendar boundaries, midweek plan changes, archive and reflection
  samples; active sessions are excluded from terminal totals.
- History type/date filters, backfill date ownership and deterministic ties.
- UI create/check-in/correct/remove, retry without losing drafts, edit/archive,
  history navigation, recap week navigation and 320 × 640 / 200% text layout.
- Static analysis clean with fatal infos; 55 Dart source/test files formatted.
- Native Gradle test task passed, retaining the seven-test policy regression
  results (native code/tests unchanged; the task is up-to-date).
- Debug and release-mode Android builds passed using Flutter 3.47.0 / Dart
  3.13.0, Gradle 8.14, AGP 8.11.1 and Kotlin 2.2.20. Existing future-support
  warnings remain visible; no validation-bypass flag was used.
- `git diff --check`, documentation/image links and unchanged NO LEAN runtime/
  configuration/dependency/test paths verified. No root tests/builds or NO LEAN
  device/storage actions were run.

Commands from `apps/intent`, with the compatible SDK selected:

```sh
dart format --output=none --set-exit-if-changed lib test
dart analyze --fatal-infos
flutter test --no-pub
flutter build apk --debug --no-pub
cd android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew :app:testDebugUnitTest
cd ..
flutter build apk --release --no-pub
```

Logs: ignored `build/phase-4-tests.log`, `phase-4-native-tests.log`,
`phase-4-debug-build.log`, `phase-4-release-build.log`. Structured proof and
synthetic v3 fixture are under `build/review/phase-4/`. NO LEAN's historical
root-suite issue remains in PHASE_1.md; its suite was not rerun/altered here.

## Native walkthrough and pictures

Used a disposable read-only Pixel 10 Pro / API 37.1 emulator clone. No physical
phone or NO LEAN installation/storage was touched. The v3 baseline contains only
synthetic Intent goals, a cancelled session, a disabled schedule and a saved
place with optional location off. No special access is needed for Phase 4.

1. Installed the saved Phase 3 APK and loaded that synthetic v3 fixture in its
   own debug sandbox. Installed Phase 4 using adb install -r. The first read
   preserved the exact v3 file bytes without rewriting.
2. Created Read ten pages through the normal UI. The first mutation wrote v4,
   retained every v3 goal/profile/session/schedule/place unchanged and created
   an immutable byte-identical legacy-v3 copy.
3. Used the ordinary check-in UI to save Done with a note, correct to Partly,
   then back to Done, retaining one entry/ID and no additional focus session.
4. Created a second planned habit without logging it. History showed the habit
   record alongside the preserved cancelled session. The current week's recap
   showed 1 logged / 2 planned dates, with 1 not logged; no success was inferred
   for the second habit.
5. Installed the final release-mode candidate in place, retaining the same signer.
   Its Today counts, habits, saved note, mixed history and recap survived. After
   force-stop/reopen, Today still showed two planned habits and one logged entry.
   Final pictures were captured from this release-mode APK. These checks used
   the app UI; Android correctly disallows debug run-as on release builds.

The committed PNGs under docs/images are unaltered running-app screenshots,
with synthetic provenance and refresh instructions in
[README pictures](features/12_README_PICTURES.md). They are examples of the
implemented flow, not evidence of a user's actual progress.

## Artifact inventory

Package **dev.abhranilpaul.intent**, label **Intent**, version **0.4.0-dev.1**,
code **4**, min API **24**, target API **36**. No new permission is added;
foreground optional location remains from Phase 3. Release requests no Internet
or background location. APK signature verification passed and retained the
Phase 3 certificate:
`e044c94c7435b155825b4bded3159f21536a6f1823cc1a56e1a33fc2c278432b`.
This is still the local Android Debug certificate, including release mode;
production signing is not established by a release-mode build.

Final SHA-256:

- app-debug.apk: `8dadf7e22d3d5067df6cf7077ba3afdd93583b7d6f154ec6ce9db9bbd3882d71`.
- app-release.apk: `2ccbd891ac9b835e7be3bda94f4982ecf3463d775a5c0a2237376f55ff6a5f48`.

Inventory: build/review/phase-4/artifacts.json. No remote push, PR, tag, GitHub
release or store publication is performed. After a v4 write, corrective rollback
requires a higher build retaining v4 readers; never clear data/downgrade.

## Before production sideload promotion

Physical/OEM background and energy reliability, API 24/permission-era checks,
TalkBack, timezone/travel/date-boundary acceptance, high-volume history, protected
long-term signing, portable backup/restore and retention controls remain open.
The [roadmap](ROADMAP.md) separates implemented scope from production readiness.

Subsequent GitHub source publication is tracked in
[GITHUB_ALIGNMENT.md](GITHUB_ALIGNMENT.md); the delivery observations above
remain historical.
