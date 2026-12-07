# Habit plans and check-ins

## Status and progress

- [x] Independent weekday habit plans and optional intention linking.
- [x] Versioned prospective edits and archive without deleting history.
- [x] Explicit Done / Partly / Skipped records, optional notes and correction.
- [x] Invocation-ordered actions and failure-safe workspace writes.
- [x] Model/controller, failed-save and narrow/large-text widget coverage.
- [ ] Physical TalkBack, date-change/travel and populated-device acceptance.

## Usage

1. Open Plans → Manage habits → Add a habit (an intention is optional).
2. Give the habit a name and choose its planned weekdays. A new plan starts
   today. No session, restriction access, location or notification is required.
3. From Today → Habit check-ins, choose a planned habit. Explicitly select
   Done, Partly or Skipped, optionally add a note, and Save check-in.
4. Choose check-in date permits today and the previous six calendar dates.
   Only habits planned for that date appear. Creation does not backfill a plan.
5. Edit check-in corrects the same habit/date entry, preserving its ID.
   Remove check-in asks for confirmation and restores Not logged.
6. Edit habit changes its name/days/link **from tomorrow**. Multiple edits for
   tomorrow use the last version; all versions are retained. Today's record
   stays attached to its original plan. Archive habit also starts tomorrow,
   asks for confirmation and retains prior plans/check-ins. Archive is final;
   create a new habit when returning to the routine.

The limit is 100 total habit plans, including archived plans. Each note permits
500 characters. Dates use the device-local calendar when recording; the chosen
habit date and recording timezone remain stored across travel. The device clock
is user-controlled. A missing record means unknown, never success/failure. A
focus session, schedule match or nearby-place observation never checks in for you.

## Implementation

- `habits/domain/habit.dart`: validated calendar dates, plan versions and entries.
- `habits/application/habit_controller.dart`: queues entire actions before clock
  refresh, then uses the existing serialized workspace commit. This preserves
  correction order even when another native status refresh is in flight.
- `habit_editor.dart`, `habits_screen.dart`, `habit_check_ins_screen.dart` and
  `check_in_editor.dart`: planning, due-day selection, explicit outcome and retry.
- `TodayHabits` adds a real-data first-run entry point; Plans manages habits.

No new permission, native component, notification or background writer is added.
Check-ins are current editable records, not an immutable audit trail. Notes are
plaintext in Intent's private sandbox. Demo remains isolated and cannot write.

## Verification

Tests cover unique concurrent corrections, reload/removal, future/old/unplanned
rejection, prospective version/archive preservation, failed-save retry, demo
write rejection and 320 × 640 / 200% text flows. Native upgrade/UI observations
and artifact identity are recorded in [PHASE_4.md](../PHASE_4.md).
