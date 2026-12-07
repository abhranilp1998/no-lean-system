# Activity history

## Status and progress

- [x] Combined saved-session / habit-check-in history.
- [x] Activity type and all/current/previous-week date filters.
- [x] Stable chronological ordering and incremental display (50 more at a time).
- [x] Links to session/reflection and current/read-only check-in details.
- [x] Filter, ordering, backfill and large-text coverage.
- [ ] Physical TalkBack and high-volume performance acceptance.

## Usage

Open Progress. Select All activity, Habits or Sessions, then choose All dates,
This week or Previous week. Entries sort newest calendar date first, then by
recording/end timestamp, with a stable ID tie-break. Show more reveals the next
50 entries when needed. Empty filters show an explicit empty message.

View / reflect opens an ended session; Open session opens a running/paused one.
View check-in opens the saved habit name/version, outcome and note. Records
outside the last seven dates are read-only. Correcting/removing a record changes
this history and the weekly recap; older correction versions are not an audit log.

Habit entries belong to the selected stored date even when backfilled later.
Session entries belong to their end date (or start date while active), rendered
in the current device timezone. Device timezone changes can move session rows
between dates; stored habit dates do not move. Saved timer time is shown for
sessions; it is not a measure of concentration. Plans and rule matches are not
manufactured activity. Unlogged habits are not inserted as successful entries.

## Implementation

`progress/domain/activity.dart` builds a pure projection from the authoritative
workspace, with no second history file or native writer.
`progress/presentation/activity_history.dart` owns filters, presentation limits
and detail navigation. Existing session/reflection controls remain available.

## Verification

Tests cover mixed history, date/type filters, backfill date ownership, stable
timestamp ties, navigation and narrow/200% text layout. The full session,
context-rule and isolation suites continue to run. See [PHASE_4.md](../PHASE_4.md).
