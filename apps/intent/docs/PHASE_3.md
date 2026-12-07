# Intent Phase 3 delivery

Date: 7 December 2026. Branch: `coral/intent-rehaul-phase-1`, continuing Phase 2
commit `63e3b3f`. Candidate: **0.3.0-dev.1+3**. Workspace schema **3**, native
restriction policy **2** (older compatible readers retained).

## Product and delivered scope

**Intent** is a private focus and habit companion that helps people prepare a
plan, protect time from distracting apps, take deliberate breaks and reflect.
This phase adds context without inventing completed sessions or habit success.

- Recurring weekday and overnight windows, explicit arming, immutable app
  snapshots, edit/disable/delete and date-scoped skip/resume controls.
- Schedule-only native restrictions; a session is not required. A visible
  foreground service stays ready outside windows, checking about every five
  seconds while idle and at 750 ms while an owner is active.
- Independent session/schedule ownership. Every matching owner protects its
  selected apps; pause/end/break affects only the session. Essential apps and
  NO LEAN remain excluded. Matching owner names explain active protection.
- Optional saved places with foreground-only location checks, manual coordinate
  entry, explicit permission/opt-in and unknown/uncertain/inside/outside states.
  Recent fixes stay in RAM and expire after two minutes. Backgrounding or
  opt-out cancels pending native checks; stale/late fixes cannot restore presence.
- One suggestion card per intention with schedule/place reasons. Reviewing and
  starting remain explicit; places never arm restrictions or start sessions.
- Compatible v1/v2 workspace reads, immutable migration sources and a v3 writer.
  Dart remains the sole history writer; native policies are derived caches.

Each feature/implementation has its own Markdown usage/progress note, indexed
in [FEATURE_PROGRESS.md](FEATURE_PROGRESS.md). See [PRODUCT.md](PRODUCT.md),
[ARCHITECTURE.md](ARCHITECTURE.md) and [ROADMAP.md](ROADMAP.md).

## Time, overlap and failure semantics

Schedule start is inclusive and end exclusive. Overnight rules belong to their
starting weekday/date. Equal times are invalid. Times follow the device-local
clock; repeated DST minutes match twice and nonexistent minutes never occur.
A skip covers only that rule's starting date, survives editing and does not
suppress another owner or next week's recurrence. Native local-clock fields
keep in-app explanations aligned with enforcement after timezone changes.

On a window opening, the native monitor recovers a foreground resume event from
at most the last 24 hours once, then reads incrementally. If no event exists,
the package remains unknown until a new resume. No usage scan runs on idle ticks.
No exact alarm, continuous enforcement, background geofence or boot auto-start
is promised. Reopen Intent after force-stop/reboot to reconcile status/policy.

A committed workspace change precedes native apply. A failed write leaves the
old committed rule intact. A failed apply is visible, retains committed intent
and can retry; file writes and Android policy apply are not one transaction.
Breaks cannot bypass schedule owners. Places use distance plus accuracy for an
inside decision; stale, missing, reboot-mismatched or future fixes are unknown.

## Automated verification

- **48 Flutter tests passed**, including the Phase 1/2 regression suite.
- Recurrence fixtures: 16 shared Dart/Kotlin cases for exact boundaries,
  overnight/week rollover, skipped occurrences and repeated/skipped DST minutes.
- Ownership tests: two schedules plus a session, pause/end, grants, deleting
  one owner, next recurrence, failed save and denied permission.
- Location tests: no queries while off, late/cancelled response on opt-out,
  accuracy uncertainty, missing/stale/future/rebooted fixes and confident inside.
- Widget flows: schedule/place creation, explicit opt-in, coalesced suggestions,
  edit preserving a skip, next recurrence without an obsolete Resume control,
  and 320 × 640 layouts with 200% text.
- **Seven JVM native tests passed** (four existing policy, three schedule/owner
  tests), including actual Calendar evaluation of DST folds and gaps.
- 43 Dart files formatted; static analysis clean with fatal infos.
- Debug and release-mode Android APK builds passed using Flutter 3.47.0 / Dart
  3.13.0, Gradle 8.14, AGP 8.11.1 and Kotlin 2.2.20. Existing future-support
  toolchain warnings remain visible; no validation-bypass flags were used.
- `git diff --check` and unchanged NO LEAN runtime/config/dependency/test paths
  against `63e3b3f` passed. NO LEAN's historical root-suite failure remains
  recorded in PHASE_1.md; its suite was not modified or rerun for this delivery.

Commands (from `apps/intent`, selecting the compatible SDK):

```sh
dart format --output=none --set-exit-if-changed lib test
dart analyze --fatal-infos
flutter test --no-pub
cd android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew :app:testDebugUnitTest
cd ..
flutter build apk --debug --no-pub
flutter build apk --release --no-pub
```

Ignored local logs are `build/phase-3-tests.log`, `phase-3-native-tests.log`,
`phase-3-debug-build.log` and `phase-3-release-build.log`. Native test XML is
under `build/app/test-results/testDebugUnitTest/`.

## Native emulator observations

Used a disposable **read-only** Pixel 10 Pro / API 37.1 emulator clone. No
physical phone, installed NO LEAN app or NO LEAN storage was accessed/changed.
Restriction permissions were granted to Intent through ADB for controlled
checks; the location prompt used the real foreground permission UI.

1. Installed the saved Phase 2 APK, created a synthetic intention via its UI,
   then upgraded with `adb install -r` without clearing data. The first read
   retained v2 bytes; the first mutation wrote v3 while preserving original
   goal IDs and an immutable, byte-identical legacy-v2 source.
2. Selected Clock and Chrome through Intent's app picker. Created/armed an
   all-week schedule through the UI. Clock's native overlay appeared without
   an active manual session.
3. Started a manual session and paused it. Clock remained restricted by the
   schedule. Skipping the schedule occurrence removed its last owner and
   released Clock; the session stayed paused. Cancelled the synthetic session.
4. Saved Library coordinates while suggestions remained off. Enabled the
   optional feature and chose Precise / While using the app in the system
   prompt. An unavailable-fix attempt stayed unknown and created no session.
5. A synthetic emulator GPS fix produced Presence: inside and Today displayed
   Nearby: Library / Review suggested session. A repeated foreground check
   retained the single cancelled session; no new session was created and the
   observation was not written to the workspace.
6. For a future-window boundary check, used a synthetic Intent-only v3 fixture
   with a start three local minutes ahead. Left Clock foreground without
   reopening it. At observation it had stayed open for 189 seconds, and the
   schedule overlay had appeared natively. No session or UI tick started it.
   The fixture timing and WindowManager proof are retained locally.
7. Installed the final release-mode APK in place with the same signer. Its
   intention, enabled two-app schedule, Library place and cancelled session
   remained visible. Today coalesced schedule and nearby-place reasons into
   one card. Skipped the occurrence through the release UI, force-stopped and
   reopened Intent, and verified the skip, place and history survived. These
   checks used the app UI, since Android disallows `run-as` for release builds.

Screenshots, the original v2 fixture and structured native proof are local,
ignored files in `build/review/phase-3/`. Overlay screenshots and WindowManager
state establish visibility; Android's accessibility XML can report the underlying
app for this deliberately non-focusable overlay.

## Artifact inventory and release status

APK identity: **dev.abhranilpaul.intent**, label **Intent**, public version
**0.3.0-dev.1**, code **3**, minimum API **24**, target API **36**. Foreground
coarse/fine location is optional. The release requests no Internet, background
location, accessibility or microphone access.

`apksigner verify` passed for both APKs, retaining the Phase 2 certificate:
`e044c94c7435b155825b4bded3159f21536a6f1823cc1a56e1a33fc2c278432b`.
The signer remains the local Android Debug certificate, including release mode;
this is not a production-signing claim.

Final APK SHA-256 digests:

- `app-debug.apk`: `388ef17a3d6746b7b945b4e8f92d5d024aefa02e91d7e8f9cb40671e3742589d`.
- `app-release.apk`: `bcf2882828a6df3791fa9f1d0cadf6f98ced7986f7a4082c0111dd6c3d8dfb0a`.

The structured inventory is `build/review/phase-3/artifacts.json`.

No branch push, PR, tag, GitHub release or store publication is performed by
this work. [RELEASING.md](RELEASING.md) keeps Intent's tags, increasing builds,
signer continuity and rollback-as-higher-build procedure independent of NO LEAN.

## Before production sideload promotion

Physical API 24/permission-era/OEM coverage, overnight/timezone travel, GPS and
approximate-only observations, disabled services, energy/screen-off reliability,
TalkBack, stable signing/backup, portable user backup/restore, retention controls
and the physical populated-upgrade matrix remain open. This delivery establishes
implemented/tested Phase 3 scope, not a production rollout. Cooperative overlays
can be bypassed through force-stop/revoked access; timer time is not concentration.
