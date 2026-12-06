# Optional place suggestions

## Status and progress

- [x] Saved-place CRUD and explicit opt-in implemented.
- [x] Foreground permission/check bridge; no background location permission.
- [x] Freshness, accuracy uncertainty, reboot and late-result guards tested.
- [x] Duplicate schedule/place reasons coalesce into one intention suggestion.
- [x] Native foreground permission, fresh inside fix and Today suggestion observed.
- [ ] Physical GPS/coarse-only, disabled-services and TalkBack matrix.

## Usage

1. Open Plans → Context rules → Add a place. Choose an intention, a name,
   latitude/longitude and radius (100–2000 metres). Saving manual coordinates
   requires no location access and does not enable monitoring.
2. If wanted, turn on Optional place suggestions and allow foreground location.
   Android may offer approximate access; that can be too uncertain for a small
   radius. Denial leaves planning, schedules and timers usable.
3. Use Check nearby places, or return to Intent while the feature is enabled.
   Use a fresh current position can fill the editor after a valid check.
4. Review Today’s suggested session. Nothing starts until you choose to start.
5. Disable suggestions to discard the in-memory fix and stop requesting checks.
   Remove saved places explicitly through their confirmation dialog.

Only the explicitly saved place coordinates are persisted. Observations remain
in memory, are never history, and expire after two minutes using monotonic time
and boot identity. Backgrounding the Activity or disabling suggestions cancels a pending native
check; late responses cannot restore a discarded fix.
No live location is sent to the restriction service, a map service or a server.

## Implementation

- `place_observation.dart`: conservative distance/accuracy classification.
- `place_controller.dart`: opt-in, generation guard and unavailable states.
- `place_gateway.dart` / `PlaceBridge.kt`: foreground one-shot location access,
  cached fixes only if recent, 15-second timeout, API 24 fallback.
- `place_editor.dart`: manual/current coordinates and goal selection.
- `context_suggestions.dart`: one card per goal with all matching reasons.

A fix is inside only when distance **plus accuracy** fits inside the radius.
Stale, future-dated, reboot-mismatched and absent fixes are unknown; accuracy
crossing the boundary is uncertain. Neither implies presence. Location never
arms restrictions, starts sessions or changes a streak.

## Verification

Tests cover opt-in (zero queries while off), late fix after disable, missing,
stale, future, rebooted, outside and uncertain fixes, successful inside matching,
coalescing and 200% text editors. Native observations and remaining phone gates
are recorded in [PHASE_3.md](../PHASE_3.md).

## Phase 4 regression

This feature remains implemented with the same native boundary. The current
64-test Flutter suite includes its existing tests; native source is unchanged.
See [PHASE_4.md](../PHASE_4.md) for the new habit/history/recap delivery and
current regression/build results. Physical acceptance gates above remain open.
