# Changelog

All notable changes to NO LEAN. Versions follow `MAJOR.MINOR.PATCH[-pre]+versionCode`
(Flutter `version:` in `pubspec.yaml`). The Android `versionCode` only ever goes up,
so every build installs over the previous one and keeps your data.

## 1.8.1 (versionCode 27100) — 2026-12-10 — stable

Fixes the mistakes Codex made in 1.8.0, and adds the BODY section. Same signing key,
installs over 1.8.0 and keeps your data. No data format change (still app state **v21**, backup **v16**).

### New
- BODY: then vs now. Enter an old fit weight and today's weight and the app works out kilos gained, percent up, gain per month, and waist and BMI against the Asian risk lines. Comes with 9 sourced body facts and AP's "~ AP" lines. Shows on Home and in receipts, never right after a log and never in notifications.

### Fixes
- Risk window is back to 17:00–21:00 (Codex had moved it to 22:00), and Sunday reminders are back to their original time.
- The "~ AP" line and the rotating receipts are back on the screen after a log. It no longer repeats the same receipt every time.
- Benzo-only and alcohol-only logs now get the safety screen after logging, with SOS.
- Two dropped hard-hitting lines are back, and the punchy receipt lines are back on Home.
- Tell now defaults to lean when you don't say what you took. Other substances still never reset the lean timer.
- One private-mode urge reminder that could give something away now stays neutral.
- Custom alerts no longer clash with app-lock notifications. They have their own notification numbers, and rescheduling alerts no longer wipes the app lock's block and health notifications.

## 1.8.0 (versionCode 27000) — 2026-12-09 — stable

First stable release since 1.6.1. Everything from 1.8.0-beta.1 and beta.2 is now
in `main`, plus the reality check and receipts (#49 and Codex's follow-up work)
and the offline self taper (#48). Same signing key, installs over 1.6.1, 1.7.x and
every 1.8.0 beta and keeps your data. The separate Intent app (#46) is not part of it.

Data formats: app state → **v21**, backup → **v16**. Steps since 1.6.1:
v18/13 (beta.1), v19/14 reflection (beta.2), v20/15 reality check and evening
alert, v21/16 taper. New sections are read whenever they are present, whatever
the number says, so beta data and every older backup still load with nothing lost.

### Included from the betas
- Everything listed under 1.8.0-beta.1 (#25–#45) and 1.8.0-beta.2 (#47) below.

### New
- Reality check: 58 sourced offline facts about money, health, weight and life, worked out with your own numbers; a rotating Home card, a fact after each log, a full screen, an optional weight log and an optional daily notice.
- Receipts: your own log, thrown back at you. Slip hours, "SOS works when you open it", back within 2 days, your own words before a use, worst weekday, money spent, broken pledges, silent evenings and more. Each one only shows when your data backs it up. Computed on the phone, never uploaded.
- AP's lines, signed "~ AP" (or your SOS contact's name), mixed into Home, the after-log sheet and the daily notice. Can be turned off.
- Evening, urge and daily recovery notices that follow your own danger hours, and a Tell box that reacts to strong cravings and mixed use.
- Offline self taper for lean: a research-based step plan, Hold, honest daily check-ins (extra lean is logged as use at the time it happened), a safety guide and an optional daily reminder.

### Fixes and changes
- Alcohol-only and other non-lean logs no longer reset the lean timer (benzo-only already didn't). Mixed logs that include lean still do.
- Private notifications are fully neutral everywhere: "Reminder — Open the app when you have a moment."
- Quiet hours end exactly at the end time (the end minute is no longer muted), the same in the app and in the background receiver.
- Mixing safety cards point to your SOS contact or a hospital; the in-card 112 shortcut is gone. The lock-screen "Call 112" is unchanged.
- "KEEP FOR AP" is back on ordinary Tell replies. Optional OpenStreetMap street tiles on the danger-zone map are still available (Settings → Street map tiles).

## 1.8.0-beta.2 (versionCode 22800) — 2026-12-08 — pre-release

Pre-release for phone testing: 1.8.0-beta.1 plus PR #47 (brutal self-reflection)
and a time editor for the Fix-your-life plan. Built from `release/1.8.0-beta.2`.
Not merged into `main`. Same signing key, installs as an update.

Data formats: app state v18 → **v19**, backup v13 → **v14** (adds `reflection`).
Every older state and backup still loads and imports with nothing lost.

### New
- Self-reflection: a nightly check-in with 3 hard questions (16:30 by default), a slip autopsy, a promise ledger, and receipts built from your own logs ("you are not improving" when the numbers say so, with credit when they don't). Silence is called out: evenings with no check-in are not counted as clean time, and there is a "be honest" back-log. Benzo-only never resets the lean timer.
- Your own words in the risk-window alert and on the widget (hidden with private wording or widget privacy). Friend notes. A weekly summary you can share yourself. Brutal or Firm tone.
- Fix your life: a plan for the risk window, a hobby picker with a 7-day try-out, money-to-life goal, one-tap move log, weekly goals, work-aware suggestions.
- Change the time of every plan item: start, length, which days, and a separate day-off time when work hours are set. Add your own items. Built-in "Get off one stop early / walk the last stretch". Optional reminder at the edited time. Today's move times can be corrected.
- Custom alerts, custom milestones, and a month calendar.

## 1.8.0-beta.1 (versionCode 22700) — 2026-11-27 — pre-release

Pre-release for phone testing. Built from `release/1.8.0-beta.1-all-open-prs`
(all open PRs #25–#45 merged on top of `main` 53344ff). Nothing here is merged
into `main` yet. Same signing key as 1.6.1 / 1.7.x, so it installs as an update.

Data formats: app state v17 → **v18**, backup v12 → **v13**. Older states and
backups (1.0.0 – 1.7.x) still load and import with nothing lost; new keys are
optional and older builds ignore them.

### Fixes
- Late-logged relapses correct milestones and best streak, using the time it happened (#25).
- PIN is required to shrink the risk window whenever a PIN is set (#27).
- Widgets screen says "1 DAY CLEAN" (#28).
- Widgets: live risk/pledge status, privacy on legacy widgets, "I USED" previews, 2x1 fit (#29).
- Biometric/PIN prompt no longer says "update clean time" for benzo-only logs (release branch).
- Timeline entry "⋮" menu is reachable by screen readers and UI automation (release branch).
- App lock re-checks the app already in front right after the lock service restarts,
  instead of waiting for the next app switch (release branch).

### Features
- Log several missed days at once, edit any single day later (#26).
- Danger zone "Did you use?" follow-up with zones-resisted count (#30).
- Optional 3-tap slip review and calm mixing safety card (#31).
- Lower-tolerance warning after a long clean streak (#32).
- Private notification wording on every alert (#33).
- Rough-day mode: calm 3-button home after a slip or "I'm struggling" (#34).
- Substance swap watch (#35).
- Hold-to-text SOS with a maps link to your own contact (#36).
- Craving-peak heads-up 30 minutes before a usual peak (#37).
- Urge timer: 10-minute ride-it-out with "what works for you" ranking (#38).
- Daily check-in notification: Okay / Struggling / Used (#39).
- Craving trigger tags, pattern insights and if-then plans (#40).
- High-risk dates planner with 3-day plan nudges (#41).
- Money saved counter and goal jar (#42).
- Weekly recap card and notification; offline doctor summary PDF (#43).
- Future-self notes (text and voice), sealed with your PIN, played at urges and after slips;
  voice recordings included in backups within the 5 MB limit (#44).
- Warm post-relapse lock screen: streak, 24-hour plan, mixing risk, breathing guide (#45).

### Known issues
- After GO HOME on the block screen, reopening NO LEAN can still show the block screen
  until the app is restarted.
- Parts of this build are not yet tested on a phone (see release notes).

## 1.7.0 (versionCode 18600–22600) — 2026-11-06 — phone-test pre-release
Not promoted to stable. See the `v1.7.0-test.1` release notes.

## 1.6.1 — Companion — 2026-11-04
Current stable release.
