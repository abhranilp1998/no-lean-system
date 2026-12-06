# Workspace v4 migration and isolation

## Status and progress

- [x] Schema 4 writer and compatible Intent v1/v2/v3/v4 readers.
- [x] Empty habit/check-in defaults on old formats; no rewrite on reading.
- [x] Immutable legacy-v3 source before first v4 replacement.
- [x] Habit IDs, unique date entries, versions and optional goal links validate.
- [x] Repository tests preserve old bytes and a synthetic sibling recovery file.
- [x] Native v3→v4 collections and exact legacy source verified through first mutation.
- [x] Release-mode in-place install and force-stop retained habits/check-in/note.
- [ ] Physical populated installed-upgrade matrix before wider distribution.

## Usage

Upgrade Intent in place using a higher actual build and the same signer.
Candidate 0.4.0-dev.1+4 uses package dev.abhranilpaul.intent. Never uninstall,
clear data, downgrade or substitute the NO LEAN package to install an update.

Reading a supported old workspace does not save it. Its next successful mutation
writes v4 and retains the old bytes as legacy-v<version>-<content UUID>.json.
Existing intentions, profiles, sessions/reflections, rules, places and opt-in
preferences survive. Old installations get no habits or fictional check-ins.

After v4 is saved, Phase 1/2/3 binaries cannot read it. A corrective release must
use a higher build with v4 readers, not a binary downgrade. Legacy copies and
previous.json are internal recovery evidence, not a user backup/restore feature.

## Implementation

`workspace.dart` adds immutable habits/checkIns collections. It rejects duplicate
IDs, duplicate habit/date entries, missing habit/version/goal references and
records on unplanned dates. Existing staging/flush/readback/previous/rename
transactions are reused. Complete habit actions queue before clock refresh;
WorkspaceController remains the sole commit writer. Native policy remains v2
and native source is unchanged by Phase 4. History/recaps are derived in Dart.

## Verification

Read-without-write, v3→v4 round trip, byte-identical legacy source after later
commits, original IDs/collections, corrupt/future format rejection, failure-safe
retry and synthetic recovery-sibling isolation are covered. Native in-place
observations are recorded in [PHASE_4.md](../PHASE_4.md). NO LEAN code, package,
configuration, data and existing release/signing setup stay independent.
