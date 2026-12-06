# Recurring schedules

## Status and progress

- [x] Weekday/overnight model, editor and enable/disable controls implemented.
- [x] Android monitor applies armed schedules without a manual session.
- [x] Exact boundary, start-day ownership and DST-minute contracts tested.
- [x] In-place v2→v3 upgrade and native schedule-only restriction observed.
- [ ] Physical-device overnight, timezone-travel and energy acceptance.

## Usage

1. Create an intention in Plans. In Prepare focus session → Choose apps, save
   the apps to protect (or leave empty for an in-app suggestion only).
2. Open Plans → Context rules → Add recurring schedule.
3. Name it, choose the intention, weekdays, start and end. Enable explicitly;
   new rules default off. With apps, usage/overlay/notification access is needed.
4. Save. The rule snapshots the profile’s current apps. Later profile edits
   do not silently change a schedule; edit/save the schedule to refresh them.
5. Use Skip this occurrence to pause only this rule for its current starting
   date; Resume this occurrence is explicit. Edit/save preserves a prior skip.
6. Disable or delete the rule to remove it from future monitoring. Deletion
   confirms and does not remove intentions or session history.

Days belong to the starting day: Monday 22:00–02:00 covers Tuesday before 02:00.
Start is inclusive, end exclusive; equal times are rejected, not treated as all
day. Times follow device-local clock minutes. Repeated DST minutes match both
times; skipped minutes do not occur. A date-scoped skip covers both repetitions.

## Implementation

`features/context/domain/context_rules.dart` owns validation/occurrence identity.
`context_controller.dart` commits before applying policy. `schedule_editor.dart`
and `context_rules_screen.dart` own editing and management. Native
`SchedulePolicy.kt` mirrors the same minute predicate; see the shared vectors
in `test/fixtures/schedule_cases.tsv` and both contract tests.

Armed app schedules keep an explicitly enabled foreground service ready outside
windows. Idle checks are about five seconds; no exact-alarm or boot-start promise
is made. Schedules never create completed sessions or productivity records.

## Verification and next checks

48 Flutter tests and seven native tests pass for the final implementation.
The native walkthrough observed Clock restricted with no active session.
Shared 16 vectors cover boundaries, week rollover, overnight, skips and DST.
Physical OEM/background/TalkBack and prolonged overnight tests remain release
gates. [Delivery record](../PHASE_3.md) records exact artifacts/limitations.

## Phase 4 regression

This feature remains implemented with the same native boundary. The current
64-test Flutter suite includes its existing tests; native source is unchanged.
See [PHASE_4.md](../PHASE_4.md) for the new habit/history/recap delivery and
current regression/build results. Physical acceptance gates above remain open.
