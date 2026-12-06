# Intent delivery roadmap

## Phase 1 — product foundation

- [x] Independent Flutter/Android app and local v1 storage.
- [x] Intent vocabulary, calm visual foundation, Today/Plans/Progress/Settings.
- [x] Create intentions with motivation, session length, and weekly target.
- [x] Persist and reload personal intentions; serialize writes and retain prior commit.
- [x] Explicit read-only demo mode with deterministic synthetic progress.
- [x] Startup errors preserve damaged/future files and prevent writes.
- [x] Architecture, isolation decision, setup, and verification documentation.
- [ ] Physical-device coexistence and TalkBack review before distribution.

See [PHASE_1.md](PHASE_1.md) for precise automated/emulator evidence.

## Phase 2 — one complete focus journey

Deliver one manual journey before expanding context rules:

1. Choose a saved intention/profile and selected distracting apps.
2. Start a session; persist lifecycle and profile snapshot.
3. Apply restrictions through an Intent-specific Android gateway.
4. Show the active intention and an explicit temporary break action.
5. Restore after process interruption; reconcile expired grants.
6. Finish/cancel and record a reflection without inventing success.

Acceptance: offline operation; duplicate-tap protection; no global unlock;
essential apps remain reachable; configuration acknowledgement/degraded states;
process-death and permission-revocation checks on a device. Distinguish elapsed
session time, restriction observations, and user-reported accomplishment.

Before background writers or multiple independently updated collections, decide
and test transactional persistence and migration from Intent v1.

## Phase 3 — context awareness

- Recurring schedules, weekday selection, overnight boundaries/timezone policy.
- Optional place-based profile suggestions, freshness and unknown-location states.
- Explain which rule matched and how overlapping plans combine.
- Coordinate reminders and deduplicate background/native callbacks.
- Versioned native policy, temporary-grant reconciliation, and health reporting.

Acceptance: stale location never implies confirmed presence; duplicates produce
one intervention; ending one session does not remove another active rule;
screen-off/reboot and background restrictions are tested explicitly.

## Phase 4 — habits and reflection

- Explicit reading/journaling check-ins; missing days remain unknown.
- Activity history and weekly recap derived from recorded events.
- Evidence thresholds and sample sizes for descriptive pattern summaries.
- Edit/archive plans with historical snapshots preserved.

## Phase 5 — release and portfolio

- User-controlled validated backup/restore with rehearsal and failure handling.
- Accessibility, physical-device matrix, and energy/background verification.
- Independent production signing and version policy for Intent.
- README demo, architecture diagram, limitations, and measured validation.
- CV bullets tied only to implemented and verified capabilities.

## Intentionally deferred

Accounts, cloud sync, AI coaching, social features, enterprise monitoring,
automatic contact messages, recovery-history conversion, and clinical content.
