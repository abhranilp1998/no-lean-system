# Intent Phase 2 delivery

Date: 7 December 2026. Branch: `coral/intent-rehaul-phase-1`, continuing the
Phase 1 commit `5336aed`. Candidate: **0.2.0-dev.1+2**, independent workspace
schema **2**, native policy contract **1**.

## Product and scope

**Intent** is a context-aware focus and habit companion. It helps people follow
through on planned work/routines when distracting apps or interruptions arise.
[PRODUCT.md](PRODUCT.md) answers the app-name, purpose and problem questions;
[ROADMAP.md](ROADMAP.md) places this delivery before GitHub sideload production.

This delivery implements one manual focus journey: choose an intention/apps,
start a session, restrict those apps, allow a deliberate one-app break,
pause/resume, finish/cancel and reflect. Context is an active session and
foreground package. Recurring schedules and location automation are later work.

## Implemented changes

- Focus-session snapshots, monotonic timing, one-active-session validation,
  process restoration, paused time exclusion, timer expiry, cancellation and
  device-restart interruption without inventing unconfirmed time.
- Per-profile app selection; essential apps and NO LEAN are excluded.
- Intent-only native gateway and user-armed foreground restriction service.
  A native pause overlay offers Open Intent and Go home; system Home/Back
  remain reachable. No AccessibilityService, full-screen intent, location or
  boot receiver is added.
- Explicit usage/overlay/notification access, recent service heartbeat,
  versioned native configuration acknowledgement, degraded status and retry.
- Reasoned 1/3/5-minute grant for one app, early end and exact native expiry;
  other selected apps stay restricted. The timer continues during such breaks.
- Optional editable reflection and persisted session history in Progress.
- Active-session entry across all four existing tabs; preview cannot arm or
  replace an active session. Read-only demo remains isolated from real records.
- v1 reader compatibility, immutable original-v1 copy, validated v2 snapshots,
  serialized commits, previous-file retention and failure-safe retry.
- Product, architecture, roadmap, GitHub sideload release and CV documentation.
  The isolated check script now includes native policy tests.

NO LEAN runtime, Android configuration, dependencies, versions, assets, tests,
storage identities and signing configuration are unchanged. No recovery import
or history conversion is present. The native restriction boundary explicitly
excludes NO LEAN and its preview packages.

## Persistence decision

Keep one authoritative file transaction and one writer. Dart serializes complete
workspace changes; native code only writes its own derived policy preferences.
It never updates workspace history. The session ID, profile/app snapshot and
reflection commit together with the rest of the workspace. A database is not
introduced solely for this release; background history writers/sync would
require a separate transactional-storage decision.

File commit and Android policy apply cannot be one atomic transaction. A failed
save cannot grant access or end the recorded session. A successful save followed
by a failed native apply retains the session, shows degraded protection and can
retry the latest revision. Old native restrictions remain bounded by their
monotonic deadline; essential exits remain available.

## Automated verification

- **35 Flutter tests passed**, including the original Phase 1 tests.
- Full journey: app picker → start → one-app break → early break end → pause/
  resume → finish → reflection. Native calls are faked in these widget tests.
- Narrow layout: 320 × 640 at 200% text for session controls and reflection.
- Controller coverage: snapshots, concurrent/duplicate start rejection,
  permission denial, native apply retry, grant scope/exact expiry, cancellation,
  reflection, process restoration, boot interruption and wall-clock changes.
- Save-failure tests: break/end operations cannot mutate committed state or
  incorrectly alter native policy; retry remains possible.
- Repository coverage: v1 original bytes survive multiple v2 commits, older
  IDs remain, broken references/future formats are rejected, and a synthetic
  sibling recovery file stays byte-identical.
- **4 JVM native policy tests passed**: one-app grant, exact grant/session
  boundaries, boot/disabled rules and essential/NO LEAN exclusions.
- Format: **31 Dart files**, no changes. `dart analyze --fatal-infos`: clean.
- Debug and release-mode Android builds passed using Flutter 3.47.0 / Dart
  3.13.0. Native test dependency JUnit was fetched after the first offline
  attempt found it missing; the repeated native test run passed.
- Gradle 8.14 / AGP 8.11.1 / Kotlin 2.2.20 emit future-support warnings. No
  build-validation bypass flags were used.
- `git diff --check`, check-script shell syntax, and byte-identical comparison
  of NO LEAN's original runtime/build/dependency/test paths passed.

Logs: ignored local `build/phase-2-tests.log` and
`build/phase-2-native-tests.log`. Native results are in
`build/app/test-results/testDebugUnitTest/`.

## Native emulator observations

Used a **read-only** Pixel 10 Pro / API 37.1 emulator instance. No physical phone
or NO LEAN installation/storage was modified. App usage, overlay and notification
access were granted to Intent through ADB for controlled testing; the ordinary
manual system-permission journey still needs physical-device acceptance.

Observed:

1. Installed the saved Phase 1 Intent APK and created a synthetic five-minute
   intention through its UI. Installed Phase 2 with `adb install -r`, keeping
   the same signer. Its original v1 data and goal IDs survived unchanged.
2. Selected Chrome and Clock. The first mutation wrote v2 while preserving the
   original v1 source. Started a real native-backed session.
3. Visually verified the restriction overlay over both selected apps. Android's
   accessibility XML reported the underlying app because this overlay is
   deliberately non-focusable; screenshots and WindowManager state confirmed
   the actual visible overlay. It was not an enforcement defect.
4. Granted Clock one minute through the Intent form. Clock was accessible while
   Chrome's overlay remained visible. Native expiry reblocked Clock with Flutter
   left in the background.
5. Revoked Intent's overlay access: the overlay was removed and the in-app
   protection state was degraded. Restored access without losing the session.
6. Session time elapsed; its terminal reason was `timerElapsed`. A synthetic
   reflection saved through the UI survived force-stop/reopen.

7. Installed the final release-mode candidate over the debug candidate without
   clearing data. Its existing goal, elapsed session and reflection remained
   visible. A new session paused/resumed, restored its active timer after
   force-stop/reopen, and retained cancellation history. These release checks
   used the app UI: Android correctly disallows `run-as` for non-debuggable builds.

Ignored captures/records are under `build/review/phase-2/`, including
`native-verification.json`, `native-break-proof.json`,
`native-release-restored-session.png`, `native-release-cancelled.png`,
`native-reflection-saved.png` and `artifacts.json`.

## Artifact and release status

APK identity: **dev.abhranilpaul.intent**, label **Intent**, version
**0.2.0-dev.1**, code **2**, minimum API **24**, target API **36**.
The release manifest has the opt-in restriction permissions and no Internet,
location, microphone or accessibility permission/service.

`apksigner verify` passed. The Phase 1 APK and both local Phase 2 build modes
retain certificate SHA-256
`e044c94c7435b155825b4bded3159f21536a6f1823cc1a56e1a33fc2c278432b`.
This remains an Android **debug key**, including the release-mode build; it is
not a production-signing claim.

Final APK SHA-256 digests:

- `app-debug.apk`: `a68581fc95c1945ca733f2ae07941958d4441a8eca682673a74a43c2af3094b4`.
- `app-release.apk`: `797f0c0f59cf0f97346b90b752c0e76c4444a3b8208fc1e18470d1ebd7462f9f`.

No remote branch push, PR, tag, GitHub release or store publication is performed
by this implementation. See [RELEASING.md](RELEASING.md) for the independent
`intent-v...` tags, increasing-build/same-signer rules and sideload procedure.

## Before production promotion

Physical-device/OEM background and energy tests, API 24/permission-era coverage,
TalkBack/full accessibility, long-term signing/recovery, portable backup/restore,
retention/deletion controls and the populated installed-upgrade matrix remain
open. Cooperative app restrictions can be bypassed by force-stop or revoked
access; a heartbeat is not proof of uninterrupted enforcement. Time elapsed is
not a claim of concentration or habit success.

NO LEAN's historical root-suite failure is recorded in `PHASE_1.md`; its files
remain unchanged and that suite was not rerun or altered for this isolated
delivery. These results establish Intent's tested scope, not a production rollout.
