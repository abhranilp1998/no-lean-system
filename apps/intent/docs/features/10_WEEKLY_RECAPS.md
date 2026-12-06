# Weekly recaps

## Status and progress

- [x] Monday–Sunday recap, current/past week navigation, no future week.
- [x] Version-aware planned/logged/unknown habit counts through today.
- [x] Ended-session outcomes and confirmed timer time; active sessions excluded.
- [x] Reflection counts with explicit sample sizes and missing/unsure states.
- [x] Year/DST boundaries, partial weeks, midweek edits/archive and layout tests.
- [ ] Physical timezone/travel, TalkBack and high-volume acceptance.

## Usage

Open Progress → Open weekly recap. Previous week / Next week browse Monday to
Sunday windows; Current week returns to the current device-local week. A current
week is labeled in progress. Future dates are excluded from due counts.

Habit records shows logged / planned dates and Not logged. Each habit separates
Done, Partly, Skipped and Not logged. Expected dates use the version effective
on each date, between creation and archive. A new plan or tomorrow's edit does
not rewrite earlier denominators. There are no inferred streaks or success rates.

Focus sessions shows finished, cancelled and interrupted outcomes with recorded
timer time. Running and paused sessions are excluded. A terminal session's whole
confirmed duration belongs to its end date in the current device timezone; this
phase does not split elapsed time across midnight or infer concentration.

Reflections, with context shows the number of reflections out of ended sessions,
then helpful/mixed/unhelpful/unsure counts and the number without a reflection.
These are descriptive self-reports, not causal advice or measured productivity.
No missing response is treated as helpful or unsuccessful.

## Implementation

`progress/domain/weekly_recap.dart` is a deterministic, on-demand projection.
Calendar arithmetic uses date-only UTC values to avoid assuming every local day
is 24 hours. Habit dates stay stored; session timestamps use the current local
zone. `weekly_recap_screen.dart` presents counts and their definitions. There
is no persisted report, scheduled job, background summary or extra permission.
Corrections intentionally update the recap when it is next viewed.

## Verification

Tests assert exact counts for partial weeks, future exclusion, mixed outcomes,
version/archive boundaries, active-session exclusion, reflection samples and
week navigation. No records produces explicit zero/unknown counts. See
[PHASE_4.md](../PHASE_4.md) for commands and native observations.
