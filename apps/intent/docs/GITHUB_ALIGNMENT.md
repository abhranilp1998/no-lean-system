# GitHub publication and branch alignment

Updated 7 December 2026. This records source publication after the historical
Phase 1–4 implementation deliveries.

## Published references

- [Intent source and README](https://github.com/abhranilp1998/no-lean-system/tree/coral/intent-rehaul-phase-1/apps/intent)
- [Draft PR #46](https://github.com/abhranilp1998/no-lean-system/pull/46)
- Head branch: `coral/intent-rehaul-phase-1`.
- Review baseline: `coral/intent-baseline` at
  `e4d6c250e4b06b2aa1867885ec9f839492f3ea2a`.

Main predates the pre-Intent NO LEAN baseline. The separate baseline reference
keeps the PR comparison limited to Intent, its isolated check script and README
introduction. Merging either branch into main is a separate review decision.
The synchronization does not change main or existing NO LEAN branches/releases.

## Progress and evidence

- [x] Four original phase commits published with their exact hashes and metadata.
- [x] README screenshots, architecture, roadmap and feature usage/progress notes
  included in the GitHub branch and draft PR.
- [x] Local rehaul branch tracks the matching remote branch.
- [x] NO LEAN runtime/configuration/dependency/test paths remain byte-identical
  to the review baseline. No installed app or user data was accessed.
- [x] Remote PR is open as draft; no merge, tag or APK release was performed.
- [x] Remote status inspected: no Actions runs or commit status checks are
  configured/present for the implementation head. Local results are not CI proof.

| Phase | Original implementation commit |
| --- | --- |
| 1 — independent planning app | `5336aed` |
| 2 — sessions, restrictions, breaks, reflections | `63e3b3f` |
| 3 — recurring rules, places, overlap | `3e8dc77` |
| 4 — habits, history, recaps | `d14703b` |

Recorded validation, artifact/signing identities and device limitations remain
in [PHASE_4.md](PHASE_4.md) and the earlier phase records. This publication adds
no application behavior, permission or data migration.

## Usage and future updates

Continue work on the rehaul branch. Commit each feature with its usage/progress
note and refresh main README pictures when visible behavior changes. Push the
branch and update PR #46 around its final scope; keep its baseline deliberate.

Before merging or publishing a sideload APK, complete the applicable review and
release gates in [ROADMAP.md](ROADMAP.md) and [RELEASING.md](RELEASING.md). Current
local release-mode builds still use a debug certificate. Source publication is
not a production release or a substitute for installed-upgrade acceptance.
