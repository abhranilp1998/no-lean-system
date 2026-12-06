# Intent architecture

Intent is an offline-first focus and habit companion. See [PRODUCT.md](PRODUCT.md)
for its purpose and [ROADMAP.md](ROADMAP.md) for the route to GitHub sideload releases.

## Independent application

Android/Dart identity remains `dev.abhranilpaul.intent` / `intent`. All app code,
Android components, dependencies, versions and generated outputs live under
`apps/intent`. No recovery package, service, file, preference namespace or
migration is imported. NO LEAN and its preview packages cannot be restricted.

## Current composition (Phase 4)

```mermaid
flowchart TD
  UI[Today / Plans / Progress / Settings] --> Workspace[WorkspaceController: serialized commits]
  UI --> Habits[HabitController: ordered actions]
  Habits --> Workspace
  Workspace --> History[Activity history / weekly recap projections]
  UI --> Context[Context rules / independent owners]
  Context --> Workspace
  Context --> Sessions[SessionController: lifecycle and native sync]
  UI --> Places[PlaceController: opt-in foreground observations]
  Places --> Location[PlaceGateway / Android one-shot location]
  Places --> Suggestions[Coalesced suggestions by intention]
  Context --> Suggestions
  UI --> Sessions
  Sessions --> Workspace
  Workspace --> Models[Validated workspace / profiles / session snapshots]
  Workspace --> Store[FileWorkspaceRepository: atomic snapshot]
  Sessions --> Gateway[RestrictionGateway / intent/restrictions]
  Gateway --> Bridge[Android permission and policy bridge]
  Bridge --> Cache[Intent-only derived policy preferences]
  Cache --> Service[Foreground service / selected-app overlay]
```

The domain imports no Flutter or Android APIs. Riverpod injects repositories
and gateways. `SessionHost` refreshes clock/health on resume and once per second
while visible. It does not persist every tick or run Dart timers as background
enforcement. Screens own forms, not lifecycle decisions.

## Persistence and migration

The workspace remains `<Intent support>/intent/workspace.json`. Schema **4** retains sessions, profiles, revision, schedules, saved places and
the default-off place preference, and adds habit plans/check-ins. Schema 1/2/3
readers remain.
Schema **1** remains readable with empty sessions/app selections and revision 0.
Reading is migration-free: a v1/v2/v3 file is rewritten only after a successful
user mutation. Before a newer-schema commit an immutable `legacy-v<version>-<content UUID>.json`
copy retains the original bytes, even after `previous.json` rotates.

The repository validates the current file again before replacement, flushes and
verifies a unique staging file, preserves the previous commit, then renames.
Damaged, foreign and future formats never become empty writable defaults.
All plan/context/habit/session/reflection mutations use one serialized snapshot queue;
UI state changes only after a successful durable write. No background component
writes the workspace. Native preferences hold only a reconstructible policy,
not a second session history or journal.

This deliberately retains a single-writer file transaction for the small local
workspace. Introducing a database is deferred until background history writers,
synchronization or independent collections actually require multi-writer/query
transactions. Native policy updates cannot be atomic with file commits: the
workspace is authoritative, followed by versioned native apply and status.
Failures stay visible and retry reads the latest committed revision.

## Session semantics

One active session is allowed. Each session stores its intention ID, title,
reason, planned duration and selected-app snapshot. Editing a profile never
changes an existing session's snapshot.

- Running → paused → running excludes recorded pause time.
- A finish records `finishedEarly` or `timerElapsed`; cancellation is separate.
- Elapsed time comes from Android `elapsedRealtime`, not wall-clock differences.
- On the same boot, process restart restores timing from persisted anchors.
- A changed boot ID or invalid monotonic anchor records an interruption; time
  that cannot be confirmed is not added. There is no automatic boot receiver.
- A one-app break lasts 1, 3 or 5 minutes (maximum five), requires a reason,
  and does not pause the session timer. Other selected apps remain restricted.
- One break can be active at a time. Its expiry is enforced natively even if
  Flutter is absent; ending it early or pausing revokes it.
- Reflection is optional and can be added/updated after a terminal outcome.
  Missing reflection is unknown, not a positive rating. Session time is not
  evidence of concentration or habit completion.

## Android enforcement

`intent/restrictions` exposes status/clock, launcher-app catalog, access settings,
and versioned policy apply. Native policy version 2 adds independent recurring schedules. A policy includes a revision, session ID, title,
boot ID, monotonic deadline, selected packages, and per-package grant deadlines.
Older revisions are rejected; the service checks deadline and boot independently.

Opt-in app usage access detects the foreground package. Display-over-other-apps
access permits a native pause overlay, with Open Intent and Go home actions.
A user-armed `specialUse` foreground service carries a visible notification while any app schedule or session is armed. Matching windows poll at 750 ms; idle schedules check about every five seconds without querying foreground apps. Clock/timezone broadcasts refresh evaluation. It stops when no owners remain armed or access is revoked and hides overlays when the screen is off or the keyguard is locked.
Launcher, dialer, maps, settings, system permission surfaces, Intent and NO LEAN
are protected at both selection/apply and enforcement boundaries.

No accessibility service, full-screen notification intent, background location permission,
all-packages permission or recovery component is used. Native views are
scrollable for large text. The service is cooperative self-management, not
parental/device-owner enforcement: force-stop, revoked access and OEM limits
can stop it. Service response/heartbeat indicates recent operation, not proof
of continuous enforcement. Lost apply acknowledgement is retried explicitly/on
resume; essentials always remain reachable.

Android's [foreground-service rules](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)
and [overlay type](https://developer.android.com/reference/android/view/WindowManager.LayoutParams#TYPE_APPLICATION_OVERLAY)
shape this boundary. Production energy, background/reboot, OEM and accessibility
acceptance remain in the release matrix.

## Demo and privacy

Demo stays opt-in, read-only, in memory, and ends after restart. It cannot be
entered during an active session or while app schedules are armed, and cannot
start sessions or arm restrictions.
Its fixtures remain distinct from real progress. Personal data stays local;
release requests no Internet access. The workspace is plaintext inside the app
sandbox, not an encrypted vault. Android backup/transfer remain disabled; a
portable backup/restore flow is still pending. Notifications use a generic title.

## Phase 3 context boundaries

See the [feature notes](FEATURE_PROGRESS.md). Schedules have independent owner IDs and app snapshots. Native enforcement unions matching owners; session grants/pause/end affect only their owner. Date-scoped skips survive edits and do not affect the next recurrence. Times follow local minute membership, including repeated DST minutes. Native clock context keeps Dart explanations consistent.

Opt-in place suggestions use one foreground request (15-second bound), canceled on background/opt-out. Recent observations stay in RAM, expire after two minutes, and must fit inside the radius including accuracy. Place matches never enter native restriction policies or start sessions. Matching reasons coalesce by intention ID. The workspace remains single-writer; no background history writer is added.

## Phase 4 habit and recap boundaries

Habit plans retain ordered versions. Creation is effective today; edit/archive
is effective tomorrow. A check-in references the version and selected local
calendar date, with recording UTC/timezone, explicit outcome and optional note.
Only one current entry is permitted per habit/date. Corrections retain its ID;
removal restores unknown. Today and the previous six dates can be corrected.
Historical entries outside that window remain readable. No native inference
creates a check-in. Archive retains plans and history.

HabitController serializes complete actions before native clock refresh so
concurrent corrections reach the workspace in invocation order. Existing file
transactions remain authoritative; no database or background writer is added.
The v4 reader validates references/versions/unique dates; the first v4 mutation
retains an immutable original v3 source. Native policy stays version 2 and native
source/permissions are unchanged by this phase.

Activity and weekly recaps are pure projections, without a second history file.
History displays 50 entries at a time. Weeks run Monday–Sunday; future due dates
are excluded. Habit date-only arithmetic avoids fixed 24-hour local-day
assumptions. Session outcomes/time belong to their terminal local date; active
sessions are excluded from recap totals. Habit dates stay stored across travel;
session timestamps render in the current device zone. Reflections always show
sample sizes and missingness. These descriptive records do not establish
concentration, habit success on unlogged days or causal productivity gains.
