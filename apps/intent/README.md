# Intent

An offline-first focus and habit companion. Prepare what matters, choose a
manageable plan, and return to it with intention.

This is **Phase 1**, an Android planning foundation. It is a separate Flutter
app in the NO LEAN repository, not an update or replacement for NO LEAN.

## Available now

- Today, Plans, Progress, and Settings with a calm visual foundation.
- Save intentions with motivation, session length, and weekly target.
- Independent validated local storage, serialized saves, and previous commit.
- Empty first launch, safe startup errors, and retry after failed saves.
- Explicit read-only demo preview with synthetic plans and sample progress.
- Scrollable narrow/large-text layouts and platform reduced-motion behavior.

Focus sessions, app restrictions, scheduled rules, location awareness, habit
check-ins, notifications, notes, backup/restore, and real insights are future
work. No protection or monitoring is active. Saving a plan creates no activity.

## Run from the repository root

Use the compatible installed Flutter 3.47 SDK (verified locally with
3.47.0 / Dart 3.13.0; exact 3.47.2 is not installed on the development machine).

```sh
cd apps/intent
flutter pub get
flutter run
```

Root-level `flutter run` still launches NO LEAN. Intent has its own
`pubspec.yaml`, lockfile, Android project, and build directory. Do not run root
release-version tooling to allocate Intent builds.

To select the local SDK explicitly:

```sh
/Users/abhranilpaul/Documents/flutter_sdks/3.47/bin/flutter run
```

## Check and build

Run from `apps/intent`:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
```

Or, from the repository root:

```sh
INTENT_FLUTTER_BIN=/Users/abhranilpaul/Documents/flutter_sdks/3.47/bin/flutter \
  bash tool/check_intent.sh
```

Dependencies can be resolved with `flutter pub get --offline` when the package
cache is already provisioned. Tests and Android builds run sequentially.

APK: `apps/intent/build/app/outputs/flutter-apk/app-debug.apk`.
Inspect the package before installation; it must be `dev.abhranilpaul.intent`.
Install only that APK to try Intent. Never uninstall, clear, downgrade, or
replace NO LEAN as part of this process.

## Explore the demo

Choose **Explore a sample workspace** on Today or enable **Demo preview** in
Settings. All destinations show a sample-data banner. The fixed sample week
has four sessions totaling 170 minutes. These are preview fixtures, not usage
measurements. Exit preview to return to your own plans; restart also exits it.

Real first launch remains empty, and demo mode makes no storage writes.
Plans can be created outside preview. Editing/deleting plans is not in Phase 1.

## Privacy and separation

| Contract | Intent | Existing NO LEAN |
| --- | --- | --- |
| Flutter root | `apps/intent/` | Repository root |
| Dart package | `intent` | `no_lean` |
| Android application ID | `dev.abhranilpaul.intent` | `com.nolean.no_lean` |
| State location | Own sandbox, `intent/workspace.json` | Existing sandbox, `recovery/current.json` |
| Workspace schema | Independent v1 | Existing recovery v18 |
| Version/build | `0.1.0-dev.1+1` | Existing version retained |
| Native services/widgets | None in Phase 1 | Existing components retained |

Intent has no account, cloud sync, analytics, or recovery-data import. Release
requests no network/monitoring permissions; debug/profile retain Flutter's
normal Internet access for development tooling. Android backup and device
transfer are disabled. Plans are local plaintext in the app sandbox, not an
encrypted vault; this version has no portable backup. Uninstalling Intent can
lose its plans. Generated release signing is still a debug configuration.

## Documentation

- [Architecture and data contract](docs/ARCHITECTURE.md)
- [Decision: independent app](docs/decisions/0001-independent-app.md)
- [Phase 1 scope, verification, and branch disposition](docs/PHASE_1.md)
- [Phased roadmap and acceptance gates](docs/ROADMAP.md)

## Portfolio positioning

Current accurate description: **An offline-first Flutter/Android planning app
with independent local persistence, failure-safe writes, accessible navigation,
and an isolated portfolio preview.**

Add claims about context rules, native app restrictions, session recovery, or
behavioral insights only after those phases are implemented and verified.
