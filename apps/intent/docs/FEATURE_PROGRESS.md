# Intent feature notes and progress

Updated 7 December 2026. Work continues on `coral/intent-rehaul-phase-1` from
Phase 3 commit `3e8dc77`. Every feature/implementation has a companion
Markdown note with usage, source ownership, progress and verification.

| Feature / implementation | Companion note | Current progress |
| --- | --- | --- |
| Habit plans and check-ins | [08_HABIT_CHECK_INS.md](features/08_HABIT_CHECK_INS.md) | Implemented; explicit outcomes, prospective versions/archive, correction/retry and large-text flows passed. |
| Combined activity history | [09_ACTIVITY_HISTORY.md](features/09_ACTIVITY_HISTORY.md) | Implemented; chronological projection, type/week filters, detail navigation and pagination. |
| Weekly recaps | [10_WEEKLY_RECAPS.md](features/10_WEEKLY_RECAPS.md) | Implemented; version-aware due/logged/unknown counts and session/reflection sample sizes tested. |
| Workspace v4 migration | [11_SCHEMA_4_MIGRATION.md](features/11_SCHEMA_4_MIGRATION.md) | Compatible v1–v4 readers; original v3 collections and immutable source preserved on native upgrade. |
| Main README pictures | [12_README_PICTURES.md](features/12_README_PICTURES.md) | Current running-app screenshots with synthetic data and relative embeds; refresh convention recorded. |
| Recurring weekday/overnight schedules | [03_RECURRING_SCHEDULES.md](features/03_RECURRING_SCHEDULES.md) | Implemented; Dart/native contracts and schedule-only device check passed. |
| Foreground place suggestions | [04_PLACE_SUGGESTIONS.md](features/04_PLACE_SUGGESTIONS.md) | Implemented; opt-in/uncertainty/cancellation tests and native fresh inside fix/suggestion passed. |
| Independent overlap ownership | [05_OVERLAPPING_RULES.md](features/05_OVERLAPPING_RULES.md) | Implemented; schedule survives session pause and occurrence skip verified. |
| Workspace v3 upgrade / data isolation | [06_SCHEMA_3_MIGRATION.md](features/06_SCHEMA_3_MIGRATION.md) | v1/v2 compatible; immutable source and in-place v2/release-mode upgrades passed. |
| Native monitor / local clock | [07_NATIVE_RULE_MONITOR.md](features/07_NATIVE_RULE_MONITOR.md) | Derived policy v2; shared DST cases and already-open app window activation passed. |

See [PHASE_4.md](PHASE_4.md) for current commands, artifacts and native results.
[PHASE_3.md](PHASE_3.md) retains historical context-rule commands, artifacts, observed device
results and unresolved physical-device gates. [ROADMAP.md](ROADMAP.md) keeps
GitHub sideload production readiness separate from feature implementation.

Future deliveries should add/update the corresponding feature note in the same
commit as implementation; keep old verification records historical and report
unknown/unverified behavior explicitly. NO LEAN's code and data stay separate.

Main README files should include current app pictures. See the [picture convention](features/12_README_PICTURES.md) for synthetic-data captions and refresh instructions.

GitHub source publication and draft PR status are recorded in
[GITHUB_ALIGNMENT.md](GITHUB_ALIGNMENT.md). Historical delivery records retain
their original distribution boundaries.
