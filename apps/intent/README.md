# Intent

**A context-aware focus and habit companion.** Prepare what matters, protect a
focus period, take deliberate breaks, and reflect on what helped.

Intent addresses automatic distracting-app use, lost focus time, interruptions
that derail plans, and the lack of a private record of what works. See the
[product definition](docs/PRODUCT.md) and [current roadmap](docs/ROADMAP.md).

## Available in Phase 3

- Independent offline-first Flutter/Android app; NO LEAN stays separate.
- Today, Plans, Progress and Settings with local intentions and focus profiles.
- One active session with persistent snapshots, pause/resume, finish/cancel,
  process-restored timing and optional reflections.
- Selected-app restrictions through Intent's own Android foreground service and
  pause overlay, with permission and recent service-status reporting.
- Reasoned 1/3/5-minute breaks for one app; other selected apps stay restricted.
- Essential apps and NO LEAN cannot be selected or blocked.
- Safe v1/v2→v3 persistence, immutable migration sources, save/retry and future-format
  protection. No account or cloud is needed.
- Recurring rules, occurrence skips, matching-owner explanations and coalesced in-app suggestions.
- Foreground-only location checks with freshness/accuracy uncertainty; no automatic location blocking.
- Explicit read-only demo preview; synthetic progress never becomes real history.

Context includes recurring local weekday/overnight schedules and opt-in foreground place suggestions. Overlapping restriction owners combine independently; stopping a session leaves schedules active. Habit check-ins, richer insights and portable backup/restore remain later work. Recorded time is not a measure
of concentration, and service status is not proof of continuous enforcement.

## Run/build independently

From the repository root:

```sh
cd apps/intent
flutter pub get
flutter run
```

Use the configured compatible Flutter 3.47 SDK; the local toolchain is 3.47.0 /
Dart 3.13.0. To select it explicitly:

```sh
/Users/abhranilpaul/Documents/flutter_sdks/3.47/bin/flutter run
```

Root `flutter run` continues to launch NO LEAN. Intent owns its pubspec, lockfile,
Android project and build output. Root release-version tooling is not used for
Intent. [Release instructions](docs/RELEASING.md) cover GitHub sideload APKs.

From the repository root, the isolated check script runs format, analysis,
Flutter tests, Android build and native policy tests:

```sh
INTENT_FLUTTER_BIN=/Users/abhranilpaul/Documents/flutter_sdks/3.47/bin/flutter \
  bash tool/check_intent.sh
```

Debug APK: `apps/intent/build/app/outputs/flutter-apk/app-debug.apk`. Its package
must be `dev.abhranilpaul.intent`. Keep NO LEAN installed and its data intact.
Intent upgrades must keep Intent's own signer and increase its actual build code.

## First focus journey

1. Add an intention in Plans.
2. Choose **Prepare focus session**, then optionally choose distracting apps.
3. Enable usage, display-over-other-apps and notification access if using
   restrictions. Choosing no apps gives a timer-only session with no monitoring.
4. Start; open the active session from any tab. Pausing releases only this session’s restrictions; schedules keep their own ownership. A temporary break permits one chosen app only if no schedule still protects it.
5. Finish/cancel, or let the time elapse. Add a reflection now or later in Progress.

Permissions are opt-in. Home, dialer, maps, settings, permission surfaces and
NO LEAN remain accessible. Restriction views offer Open Intent and Go home.
Force-stop, access revocation and OEM battery behavior can stop monitoring;
reopen Intent to inspect status and reconcile the session.

## Demo, privacy and data

Demo is a labeled in-memory preview in Settings/Today, unavailable during an
active session or while app schedules are armed. Exiting/restarting restores personal plans. It makes no writes
and cannot start sessions. The fixed sample week has four sessions/170 minutes.

| Contract | Intent | NO LEAN |
| --- | --- | --- |
| Flutter root | `apps/intent/` | Repository root |
| Android package | `dev.abhranilpaul.intent` | `com.nolean.no_lean` |
| Workspace | Own sandbox `intent/workspace.json` | Existing sandbox `recovery/current.json` |
| Current schema | 3; v1/v2 readers retained | Existing recovery readers unchanged |
| Candidate | `0.3.0-dev.1+3` | Existing version unchanged |
| Native services | Intent-only restriction service | Existing components unchanged |

No recovery data is read, migrated or imported. Plans/reflections remain
plaintext in the app-private sandbox. Android backup/transfer are disabled;
portable backup/restore and retention controls are release-hardening work.
Uninstalling Intent can lose its data. Release requests no Internet permission;
debug/profile retain Flutter development access. Foreground coarse/fine location is optional; background location is not requested. No analytics or accessibility
service is used. Current release-mode signing is still a local debug key.

## Documentation and evidence

- [Product name, purpose and problems](docs/PRODUCT.md)
- [Architecture and data contract](docs/ARCHITECTURE.md)
- [Roadmap and production readiness](docs/ROADMAP.md)
- [Phase 3 delivery record](docs/PHASE_3.md)
- [Feature notes with usage and progress](docs/FEATURE_PROGRESS.md)
- [Historical Phase 2 implementation/verification](docs/PHASE_2.md)
- [GitHub sideload release gates](docs/RELEASING.md)
- [Independent app decision](docs/decisions/0001-independent-app.md)
- [Historical Phase 1 delivery](docs/PHASE_1.md)

## CV positioning

**Intent — Offline-first Focus & Habit Companion | Flutter, Dart, Kotlin, Riverpod**

Built an offline-first Flutter app with native Kotlin restrictions, recurring
weekday/overnight rules and independent overlap ownership. Added opt-in
foreground place suggestions with freshness/accuracy checks, versioned local
migration, failure-safe writes, monotonic session timing and explicit degraded
service states. Verified with 48 Flutter and seven native policy tests.

Describe observed tests and supported platforms accurately; do not claim
unmeasured productivity improvements, location automation or production rollout.

## Phase 3 usage

Open **Plans → Context rules** to create or edit schedules, enable/disable them, or skip one matching occurrence. Choose apps in the intention’s focus profile before saving a schedule; the schedule snapshots that selection. Armed app schedules keep a visible service ready outside their windows. Activation may take about five seconds while the service runs. Reopen Intent after force-stop/reboot to inspect monitoring.

Enable **Optional place suggestions** only if wanted. Save a named place using coordinates or a fresh position, then **Check nearby places**. A fresh fix must fit inside the radius including its accuracy margin; stale, uncertain and missing fixes do not suggest presence. Places never start sessions or restrictions automatically.
