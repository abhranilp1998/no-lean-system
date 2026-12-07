# Intent: product definition

## Name and purpose

**Intent — a context-aware focus and habit companion.**

Intent helps people follow through on planned work and personal routines when
distractions arise. The product loop is: choose an intention, protect a focus
period, take deliberate breaks, and reflect on what helped.

The initial audience is students, developers, independent workers, and people
making time for reading or a personal project. The core experience works offline
without an account, server, or recovery/clinical context.

## Problems addressed

| Problem | Intent's response | Evidence boundary |
| --- | --- | --- |
| Opening distracting apps automatically | User-selected restrictions during a session or recurring schedule | Permission/service health is visible; not tamper-proof device management. |
| Forgetting to start a planned routine | Weekday/overnight schedules and explicit review suggestions | Schedules protect apps without creating fictional sessions. |
| Wanting a cue in a useful place | Optional foreground nearby-place suggestion | Fresh, accurate fixes only; no automatic session or background tracking. |
| Confusing overlapping plans | Independent owner names and date-scoped schedule skips | Ending a session releases only its owner. |
| Losing track of planned focus time | A persistent, resumable timer attached to an intention | Session time does not establish concentration. |
| An interruption derails the whole plan | A reasoned, expiring break for one app; optional explicit pause/resume | A per-app break does not grant access to every selected app. |
| Not knowing which routines help | Explicit habit check-ins, saved sessions and weekly recaps | Helpfulness is user-reported; no causal or clinical claims. |
| Sensitive personal records require a cloud account | Local app-private state and no account requirement | The workspace is plaintext in the Android sandbox; portable backup is still pending. |

## Example journey

“I want to study for 25 minutes. Pause the apps I tend to open automatically.
If I need one of them, let me choose a short, deliberate break. At the end,
let me record what I actually accomplished.”

## Where we are

- Phase 1 is committed at `5336aed`: independent app identity/storage, planning,
  four destinations, explicit isolated demo, and failure-safe persistence.
- Phase 2 delivered the first real focus journey: sessions, app selection,
  native restrictions, temporary grants, interruption recovery, and reflection.
- Phase 3 adds recurring weekday/overnight schedules, opt-in foreground place suggestions, and independent overlap ownership. Richer habit analysis remains later work. Context rules never invent completed sessions.
- Phase 4 adds versioned weekday habits, explicit check-ins/corrections, combined
  activity history and weekly recaps with sample sizes and missingness. Unlogged
  days stay unknown; session time never automatically completes a habit.
- Distribution target: versioned APKs through **GitHub prereleases/releases**
  for sideloading. No Play Store release is required for this stage. Publishing
  is a separate action after the release gates in [RELEASING.md](RELEASING.md).

## Separation from NO LEAN

Intent is a distinct app (`dev.abhranilpaul.intent`) in the same repository.
It never imports, migrates, rewrites, or rebrands installed recovery data.
NO LEAN and its preview packages are also excluded from Intent's restrictions.
