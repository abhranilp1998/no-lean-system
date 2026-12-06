# Intent feature notes and progress

Updated 7 December 2026. Work continues on `coral/intent-rehaul-phase-1` from
Phase 2 commit `63e3b3f`. Every Phase 3 feature/implementation has a companion
Markdown note with usage, source ownership, progress and verification.

| Feature / implementation | Companion note | Current progress |
| --- | --- | --- |
| Recurring weekday/overnight schedules | [03_RECURRING_SCHEDULES.md](features/03_RECURRING_SCHEDULES.md) | Implemented; Dart/native contracts and schedule-only device check passed. |
| Foreground place suggestions | [04_PLACE_SUGGESTIONS.md](features/04_PLACE_SUGGESTIONS.md) | Implemented; opt-in/uncertainty/cancellation tests and native fresh inside fix/suggestion passed. |
| Independent overlap ownership | [05_OVERLAPPING_RULES.md](features/05_OVERLAPPING_RULES.md) | Implemented; schedule survives session pause and occurrence skip verified. |
| Workspace v3 upgrade / data isolation | [06_SCHEMA_3_MIGRATION.md](features/06_SCHEMA_3_MIGRATION.md) | v1/v2 compatible; immutable source and in-place v2/release-mode upgrades passed. |
| Native monitor / local clock | [07_NATIVE_RULE_MONITOR.md](features/07_NATIVE_RULE_MONITOR.md) | Derived policy v2; shared DST cases and already-open app window activation passed. |

See [PHASE_3.md](PHASE_3.md) for final commands, artifacts, observed device
results and unresolved physical-device gates. [ROADMAP.md](ROADMAP.md) keeps
GitHub sideload production readiness separate from feature implementation.

Future deliveries should add/update the corresponding feature note in the same
commit as implementation; keep old verification records historical and report
unknown/unverified behavior explicitly. NO LEAN's code and data stay separate.
