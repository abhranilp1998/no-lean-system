# Native rule monitor and local clock

## Usage

Arm a recurring schedule with selected apps from Plans → Context rules. Allow
usage, overlay and session notifications when requested. A visible foreground
service stays armed outside windows; opening Intent restores service status
and retries the current committed policy. Disarm every schedule and end/pause
sessions to stop monitoring. No exact alarm or boot auto-start is used.

## Implementation

- `SchedulePolicy.kt`: local weekday/minute membership and occurrence identity.
- `FocusPolicy.kt`: union of independent owners; essential-app exclusions win.
- `RestrictionBridge.kt`: version 2 policy validation and durable derived cache;
  v1 cache readers remain. Clock fields come from one native wall-clock sample.
- `FocusRestrictionService.kt`: active checks at 750 ms; idle schedule checks at
  five seconds without querying app usage. Clock/timezone broadcasts refresh
  evaluation. Activation recovers the most recent resumed app from at most
  24 hours of local usage events once, then uses incremental reads. An app
  without a resume event in that lookback is unknown until its next resume.
  There is no claim of continuous enforcement or exact activation.
- Native code never writes workspace history or reads NO LEAN storage.

## Progress

- [x] Implemented and compiled in the debug APK.
- [x] Seven native tests passed, including the shared 16 recurrence vectors,
  repeated/skipped DST clock minutes and independent ownership.
- [x] Native schedule/overlap/location walkthrough recorded in PHASE_3.md.
- [x] Future window restricted Clock already foreground for 189 seconds.
- [x] Debug and release-mode candidate inventory recorded in PHASE_3.md.
- [ ] Physical-device energy, OEM background limits and TalkBack acceptance.

## Clock semantics

Rules follow device-local clock minutes. Overnight days belong to the start day;
end boundaries are exclusive. A repeated DST minute matches both times; a
skipped local minute never occurs. Skipping an occurrence skips both repetitions
of that starting date. Travel/timezone changes follow the new device-local
clock. Session duration remains monotonic and is not reset by wall-clock edits.

After force-stop/reboot, reopen Intent to inspect/re-arm monitoring. Android
background limits and missing access remain visible release gates.

## Phase 4 regression

This feature remains implemented with the same native boundary. The current
64-test Flutter suite includes its existing tests; native source is unchanged.
See [PHASE_4.md](../PHASE_4.md) for the new habit/history/recap delivery and
current regression/build results. Physical acceptance gates above remain open.
