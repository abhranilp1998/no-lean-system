# NO LEAN 1.8.0-beta.1 phone test checklist

## Build being tested

- GitHub pre-release: [v1.8.0-beta.1](https://github.com/abhranilp1998/no-lean-system/releases/tag/v1.8.0-beta.1)
- Published: 27 November 2026, India time
- Version code: `22700`; tag: `v1.8.0-beta.1`
- Release branch commit: `65a7797` (`release/1.8.0-beta.1-all-open-prs`)
- This is a beta. The latest stable release remains 1.6.1; the beta’s PRs are not merged into `main`.
- Candidate APKs: ARM64 for most Android phones; universal for other ABIs and x86_64 emulators. Verify the APK against the release's `SHA256SUMS.txt` before installing.

The release reports 1,365 Flutter tests passed, 1 skipped, 0 failed, and 46 Android JVM tests passed. This checklist covers the remaining hands-on checks and high-risk regressions. Those automated results are from the GitHub release notes; this checklist has not been run yet.

## Test record

- Tester / date:
- Phone model / Android version:
- Installed version before upgrade:
- APK variant / SHA-256 verified:
- Result: Pass / Fail / Blocked
- Notes or screenshots:

## 1. Prepare and upgrade

- [ ] Use a spare phone or emulator with synthetic recovery history where possible. Keep a separate backup of any data you need.
- [ ] In the installed app, export a backup from **Settings → Export backup** and confirm the file is saved and non-empty.
- [ ] Install the matching `1.8.0-beta.1` APK over the existing app. Do not uninstall the old app or clear its data.
- [ ] Confirm Android accepts the update and the app opens. Confirm Settings reports version `1.8.0` / build `22700` (the device may show only the public version in Android App Info).
- [ ] Confirm existing PIN, settings, recovery events, dates, IDs, counters, and widgets remain present after upgrade and after force-stop/reopen.
- [ ] Import a backup from an older build if available (release notes claim support for backups from 1.0.0 through 1.7.x). Confirm records merge without duplicates or disappearing, and local privacy/lock settings are not overwritten.
- [ ] Export a new backup and confirm it completes. If voice notes are added below, also verify the backup stays within the stated 5 MB limit.

## 2. Recovery history, slips, and safety

- [ ] Log a relapse with a past occurrence time. Confirm the clean-time counter, best streak, milestones, and timeline use the actual occurrence time, not the time it was entered.
- [ ] Log a benzo-only event. Confirm it appears for safety/history while the lean clean timer and lean milestones remain unchanged.
- [ ] Log a mixed event and a lean/codeine event. Confirm the lean timer resets and the event appears correctly in history.
- [ ] Log several missed days in one action; then edit one of those days. Confirm only the selected day changes and totals, heat map, and timeline agree.
- [ ] Enable the optional three-tap slip review. Complete it, then repeat with it disabled. Confirm the setting is optional and the event is recorded once in either path.
- [ ] Review the post-slip mixing safety card. Confirm it is calm, understandable, and does not block access to immediate help.
- [ ] After a slip or selecting “I’m struggling,” confirm Rough-day mode offers its three intended actions and does not show the ordinary streak-focused home as the only path.
- [ ] After a long clean streak, trigger or inspect the lower-tolerance warning. Confirm it appears at the intended threshold and does not claim that tolerance makes use safe.
- [ ] Open the post-relapse lock screen. Check streak context, the 24-hour plan, mixing-risk information, and breathing guide; confirm the PIN/authentication flow remains usable.

## 3. App lock and risk-window protection

- [ ] Set a relapse PIN, then shorten an armed risk window. Confirm the PIN is required before protection hours are removed; extending protection remains available without authentication.
- [ ] Enable the app lock and restart its service while a lockable app is already open. Confirm it detects the currently open app without requiring another app switch.
- [ ] Trigger the block screen, choose **Go home**, then reopen NO LEAN. Record whether the Calculator block screen appears. This is a known issue in this beta: it may persist until NO LEAN is restarted.
- [ ] Confirm SOS, Call 112, and Go home remain reachable from the block screen, and the exit plan still follows its configured wait/budget/PIN rules.
- [ ] Log a benzo-only event while the relapse lock is active. Confirm the authentication prompt does not incorrectly say it will update lean clean time.

## 4. Widgets, danger zones, and notifications

- [ ] Add or refresh each available widget size. Confirm the 1-day label reads “1 DAY CLEAN,” 2×1 content fits, and live risk/pledge status updates.
- [ ] On a legacy widget, enable privacy/hide-sensitive wording and confirm sensitive labels stay hidden. Preview a relapse (“I USED”) state and confirm it is accurate.
- [ ] Enter and leave a danger zone. Confirm the “Did you use?” follow-up appears at the intended time, can be answered, and the resisted-zone count changes only when appropriate.
- [ ] Test danger-zone exit while the app is backgrounded and after a restart; confirm the zone state and follow-up do not duplicate or get stuck.
- [ ] Review notification previews on the lock screen for every enabled notification type. Confirm private wording does not reveal substance use or other sensitive details.
- [ ] Configure a usual craving peak and confirm the heads-up arrives 30 minutes before it. Check quiet hours and notification permission behavior.
- [ ] Schedule and respond to the daily Okay / Struggling / Used check-in notification. Confirm each answer opens the correct flow and is logged once.

## 5. New planning and craving tools

- [ ] Run the 10-minute urge timer through completion and early exit. Mark what helped; confirm the helpful-action ranking updates and survives app restart.
- [ ] Add craving trigger tags, record several cravings, and review pattern insights. Add an if-then plan and confirm it is visible when relevant.
- [ ] Add a high-risk date and make the three-day plan. Confirm date/time boundaries, reminders, and edits behave correctly.
- [ ] Configure the substance-swap watch, record a relevant substitute event, and confirm the warning/history is specific and does not reset the lean timer for benzo-only use.
- [ ] Review the money-saved counter and goal jar. Change the configured inputs, restart the app, and confirm the totals and goal progress remain consistent.
- [ ] Review the weekly recap card and notification across a week boundary or test fixture. Confirm counts match the timeline.
- [ ] Generate and open/share the doctor summary PDF with the phone offline. Confirm it is readable, contains the expected summary, and excludes private fields that should not be included.
- [ ] Create a future-self text note and a voice note, seal them with the PIN, then play them from the urge and post-slip entry points. Confirm a wrong PIN does not reveal or play sealed content.
- [ ] Export a backup containing a voice note; import it on a disposable install if available. Confirm the attachment is retained and the documented 5 MB limit is enforced clearly.
- [ ] Use hold-to-text SOS with a test contact you control. Confirm the hold gesture is deliberate, the composed message contains the intended maps link, and sending requires the expected user action.

## 6. Accessibility and release-specific checks

- [ ] With TalkBack enabled, reach and operate the timeline entry “⋮” menu; verify each action has a useful spoken label and focus order.
- [ ] Repeat key actions with UI automation/accessibility focus if available.
- [ ] Confirm the screen-awake behavior returns to normal after this build; the release notes say the debug-session wakelock is off.
- [ ] Restart the app and phone after the main flows. Confirm reminders, widget status, lock service, and saved data recover without duplicate events or stale screens.

## Known gaps to report separately

- Reopening NO LEAN after **Go home** can still show the Calculator block screen until the app is restarted.
- The app-lock service restart fix and benzo-only authentication prompt fix passed tests but had not been rechecked on a phone for this release.
- Weekly recap/PDF, future-self notes and voice, post-relapse lock screen, danger-zone exit, widgets, high-risk dates, and money-saved behavior were not yet phone-tested on this exact build according to the release notes.

## Results

| Area | Pass / Fail / Blocked | Notes |
| --- | --- | --- |
| Upgrade and data retention | | |
| History and event calculations | | |
| PIN, risk window, and app lock | | |
| Widgets and notifications | | |
| Danger zones and location | | |
| Craving and planning tools | | |
| Money saved, recap, and PDF | | |
| Future-self text and voice | | |
| SOS and accessibility | | |
