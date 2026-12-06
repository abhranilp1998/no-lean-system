# Overlapping rule ownership

## Status and progress

- [x] Union of independent schedule and session owners implemented.
- [x] Matching names exposed in Today, Context rules and the native overlay.
- [x] Session grants cannot bypass schedule owners.
- [x] Pause/end/skip and recurrence regression tests passed.
- [x] Native schedule survived a session pause; skipping released its owner.
- [ ] Physical-device multi-app/OEM/accessibility acceptance.

## Usage

Open Context rules to see which owners match now. An app remains restricted
while **any** owner protects it. Pause/finish a session to release that session;
use Skip this occurrence or disable a schedule to release that schedule.

A session break applies only to its selected app and session. If a schedule
still protects that app, the break request explains that the schedule must be
managed first. Manage context rules remains reachable from a session. Essentials
and NO LEAN cannot be restricted, regardless of owner or cached policy.

## Implementation

`matchingOwners` is the pure Dart explanation engine; `FocusPolicy.owners` is
native enforcement. Each owner has an independent stable ID. Names are sorted
by ID for deterministic explanations. A native grant only suppresses a matching
session package; schedule predicates are then evaluated independently.

Workspace mutations are serialized; policy version 2 contains the complete
current schedule list and manual session. One apply cannot globally unlock
another owner. Skips are stored per rule and starting date, retained on edit,
and do not affect another rule or the next week.

## Verification

Dart/native tests use the same recurrence cases. Tests cover two schedules plus
a session, a one-app grant, pause/end, removing one owner, next recurrence,
permission denial, write/apply failure, and editing a skipped occurrence.
Emulator screenshots show schedule-only blocking and persistence across pause;
WindowManager confirms that skipping removes the last active overlay.

Suggestions coalesce by intention ID: matching schedules and nearby places
produce one review card with multiple reasons, not repeated automatic sessions
or notifications. Session/activity history remains explicit.

## Phase 4 regression

This feature remains implemented with the same native boundary. The current
64-test Flutter suite includes its existing tests; native source is unchanged.
See [PHASE_4.md](../PHASE_4.md) for the new habit/history/recap delivery and
current regression/build results. Physical acceptance gates above remain open.
