# Intent Phase 1 delivery record

## Scope and branch

- Requested: implement Intent as a separate app in the same repo, preserving
  NO LEAN and its data; use a dedicated rehaul branch with documentation.
- Branch: `coral/intent-rehaul-phase-1`.
- Base: `e4d6c25` on `coral/1.8-help-now`; the original branch remains intact.
- Scope: standalone `apps/intent/`, a discovery link in root README, and
  `tool/check_intent.sh`. NO LEAN runtime/build/dependency sources are unchanged.
- Version: `0.1.0-dev.1+1`; independent workspace schema 1.

## Implemented behavior

Four destinations provide a calm planning foundation. Users can create an
intention, optional reason, session duration (5–180 minutes), and weekly target
(1–14). The goal and its profile commit together and reload after restart.
The editor keeps entered text after a save error for retry; cancelling does
not save. There is no plan editing/deletion UI in this first slice.

First launch is empty. Sample plans/progress require explicit demo preview,
are labeled throughout, cannot be edited, and never write to the repository.
Exit/restart returns to personal plans. Real progress stays empty because
Phase 1 has no session recorder. The interface explicitly says protection is
not active; there are no nonfunctional Start/Enable controls.

## Feature disposition

- Kept in NO LEAN: every existing feature, version, native component, data
  reader/writer, widget, asset, permission, and signing configuration.
- Added in Intent: standalone app identity, planning model/repository/controller,
  navigation/theme, intention editor, empty/progress/error states, demo fixtures.
- Replaced in Intent's experience: recovery vocabulary, counters and clinical
  presentation with focus intentions and transparent planning status.
- Removed from NO LEAN: nothing.
- Deferred: focus timer/lifecycle, restrictions, schedules, geofences, habit
  check-ins, reminders, private notes, backup/restore, and real insights.

## Verification

Results are recorded after the final implementation checks. Test source covers:

- Separate Android identity and absence of recovery imports/services/permissions.
- Empty/read-only startup and explicit in-memory demo.
- Serialized concurrent saves, save rollback/retry, and restart persistence.
- Validated workspace round trips, invalid references and unknown schemas.
- Byte-identical synthetic sibling recovery data and failed-file-write behavior.
- Four-tab navigation, editor/save/retry, narrow layout at 200% text.
- Deterministic screen captures for visual inspection.

### Final run results

- Toolchain: Flutter **3.47.0 / Dart 3.13.0**. The exact 3.47.2 patch named in
  the historical NO LEAN SOP is not installed. Intent pins Gradle 8.14,
  AGP 8.11.1, and Kotlin 2.2.20 to the available baseline. Flutter emitted
  future-support deprecation warnings for that toolchain; no validation bypass
  flags were used.
- `flutter pub get --offline`: passed, scoped to Intent's own lockfile.
- `dart format --output=none --set-exit-if-changed lib test`: **19 files,
  no changes**.
- `flutter analyze --no-pub` and `dart analyze --fatal-infos`: **no issues**.
- `flutter test --no-pub`: **18 passed**, including the 320 × 640 / 200% text
  navigation/editor regression and all persistence/demo-isolation checks.
- Four fixture screen captures were generated with real Roboto/Material fonts;
  Today, Plans and Progress were visually inspected. Local ignored artifacts:
  `build/review/phase-1/{today,plans,progress,settings}.png`.
- `flutter build apk --debug --no-pub`: **passed**. `aapt` verifies label
  **Intent**, package **dev.abhranilpaul.intent**, version **0.1.0-dev.1**,
  code **1**, minimum API **24**, target API **36**. The debug APK requests
  Internet for Flutter tooling and its package-scoped receiver permission;
  no location, usage, overlay, notification or microphone access is requested.
- `apksigner verify --print-certs`: passed. Debug signer SHA-256:
  `e044c94c7435b155825b4bded3159f21536a6f1823cc1a56e1a33fc2c278432b`.
- APK: `build/app/outputs/flutter-apk/app-debug.apk`; SHA-256:
  `eb9a9eb29f14e3aa1d2d2fab9ca2b3bc4f327b6ad11a830aaad2c384ba0e7657`.
- `bash -n ../../tool/check_intent.sh` and `git diff --check`: passed.
- `git diff --exit-code e4d6c25 -- lib android pubspec.yaml pubspec.lock assets
  test integration_test` at the repository root: passed. The original app's
  runtime, platform configuration, dependency versions, assets and tests remain
  byte-identical to the starting commit.

### Existing-app regression check

The unmodified root suite completed with **1,383 passed, one skipped, one
failed**. The failure is `zone_use_check_card_test.dart`, “YES opens the logger
at the visit time with the place filled in”, at line 151 (expected the logger
sheet, found none). The real-export check remains environment-gated/skipped.

The same failure reproduced in a temporary clean checkout of **e4d6c25**, with
the original locked dependencies: **6 passed, 1 failed** in that test file.
No Intent sources exist in that checkout. This is a pre-existing baseline
failure, not a passing NO LEAN regression gate; it was not fixed as part of
the explicitly isolated app work. The temporary checkout was removed.

Logs are retained locally under `build/review/phase-1/` as
`no-lean-regression.log` and `no-lean-baseline-zone-test.log`.

### Emulator check

The available API 37 emulator had neither package installed. The pre-existing
NO LEAN debug APK was installed only as an empty coexistence baseline; Intent
was installed with its different package. No existing user installation was
updated, uninstalled, cleared, or downgraded.

Native plan save, process restart, demo isolation, and package coexistence
**passed**. The saved goal/profile reload after process restart; entering demo
leaves the personal workspace byte-identical; restart exits demo and restores
the personal plan. Both Android package paths remain installed. Results are
recorded in `build/review/phase-1/native-verification.json`, with native Today,
editor, saved-plans and demo-progress screen captures alongside it.

NO LEAN inspection was read-only: its empty baseline file inventory remained
unchanged before and after Intent use. That empty baseline is not
proof about populated installed recovery history; populated data isolation is
covered by temporary-directory repository tests.

Automatic approval review rejected a proposed write of synthetic records into
NO LEAN's emulator sandbox because it conflicted with the user's preservation
requirement. The write did not run and was not retried. Safe verification uses
Intent-only writes, read-only baseline inspection, and temporary fixtures.

## Distribution boundary

No store publication, GitHub release, tag, or remote PR is part of this delivery.
The implementation is kept on its dedicated local branch. Intent's generated
release configuration uses a debug signing key; independent production signing
is future work. Physical-device coexistence with populated user history,
TalkBack, and OEM behavior remain separate gates. Session/restriction acceptance
belongs to Phase 2 and is not implied by this planning preview.
