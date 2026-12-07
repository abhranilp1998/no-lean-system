# Workspace v3 and upgrade integration

## Status and progress

- [x] v1/v2 compatible reader and v3 writer implemented.
- [x] Immutable legacy-v1/v2 source copies retained before v3 replacement.
- [x] Existing IDs, sessions, profile selections and reflections preserved.
- [x] Native policy v1 readers retained; new applies use policy v2.
- [x] Read-only emulator v2→v3 upgrade and legacy source verified.
- [x] Final release-mode install retained rules, places, skip and session history.
- [ ] Physical populated installed-upgrade matrix before distribution.

## Usage and data boundaries

Install a higher-build, same-signer Intent APK with `adb install -r`. No data
clear, uninstall or downgrade is an upgrade strategy. Current candidate is
`0.3.0-dev.1+3`, package `dev.abhranilpaul.intent`. NO LEAN remains independent.

First read of v1/v2 does not rewrite the workspace. The next successful mutation
adds empty/default context fields, retaining prior records and identifiers.
`legacy-v<version>-<content UUID>.json` preserves original bytes before commit.
`previous.json` rotates normally without deleting that migration source.

## Implementation

`workspace.dart` adds schedules, places and a default-off place preference.
IDs/references, limits (20 schedules/20 places), times and coordinates validate.
`workspace_repository.dart` revalidates the current file, verifies staging bytes,
retains previous/source copies and atomically renames. Unsupported/damaged data
never becomes empty writable defaults. No recovery-state reader is imported.

Dart remains the only history writer. The Android schedule monitor stores a
reconstructible policy in Intent-only preferences; location fixes are in RAM.
No new background workspace writer or database migration is introduced.

## Verification and rollback

Repository/controller tests preserve older IDs/history, round-trip new fields,
keep synthetic sibling recovery data byte-identical, reject future formats and
retain committed state after write failure. Native walkthrough compared the v2
source and v3 goal IDs before/after in-place install and first mutation.

After v3 is saved, Phase 1/2 cannot read it. A corrective release must have a
higher build and retain v3 readers. See [RELEASING.md](../RELEASING.md).

## Phase 4 continuation

The current writer is schema 4; schema 3 remains readable and the observations
above are historical. See [Workspace v4 migration](11_SCHEMA_4_MIGRATION.md)
for habit/check-in validation and the next immutable-source upgrade.
