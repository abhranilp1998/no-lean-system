# Practical core priorities — 1 December 2026

The user is running **1.8.0-beta.1**. Start from the tagged release at
`65a7797`, not the older `main` data readers. PRs #25–#45 are already combined
in that beta; do not recreate their features or merge them blindly.

Backward compatibility is mandatory for every delivery. Keep the package,
installed compatible signer, storage/secure-storage identities, existing
widget entry points, state v18 readers, backup v13 readers and Android API 24
support. UI changes do not need a schema bump. Preserve existing tools and
navigation while making the primary actions easier to reach. No uninstall,
storage clear, forced downgrade or reset is an upgrade path.

## Ordered deliveries

| Order | Delivery | Acceptance |
|---|---|---|
| P0.1 | Release version guard | Parse prereleases correctly; inspect the source of legacy buildless tags; include actual distributed APK codes/ABI offsets when reserving a candidate; reject lower/reused builds and malformed release sources. |
| P0.2 | Blocking-screen exit | GO HOME and Back close the block route before Android backgrounds the app; delayed/failed launcher replies must not leave the old page on return. No temporary unlock, weaker policy or history change. Verify new block requests still enforce protection. |
| P0.3 | Zone-flow verification | Resolve stale test controls and inspect the saved-zone state. Distinguish an automation/viewport issue from a save defect; then validate foreground entry → alert → SOS. Real-phone background/reboot checks remain a separate release gate. |
| P1.1 | Help now within reach | A fixed, accessible action on all five existing tabs opens the existing SOS flow without scrolling or authentication. Preserve lock-screen SOS, route de-duplication, long-press contact behavior on existing buttons and all old tabs/tools. Test narrow/large-text layouts. |
| P1.2 | Honest progress labels | Separate confirmed no-use days, inferred/unlogged days, completed exercises and reported outcomes. Keep original events; do not silently reinterpret or delete history. Agree the display rules before changing counters or exports. |
| P1.3 | Resumable help session | Connect existing personal plans, contact, SOS and Ride it out. Restore an interrupted session after process death; one session owns one optional follow-up. Add optional state with old-format defaults and round-trip coverage. |
| P1.4 | Coordinated reminders | Coalesce overlapping non-critical prompts and cancel answered follow-ups. Preserve explicitly armed critical alerts, quiet hours and privacy. Test scheduling, cancellation, resume and clock/timezone changes. |
| P2.1 | Finish-later inbox | Extend the existing `needsDetails` flow to drafts/incomplete entries. Keep unknown facts unknown, make correction explicit and avoid duplicate events. |
| P2.2 | Test my protection | Build on existing Shield health with a safe rehearsal and last-tested result. Permissions/heartbeat must not be presented as proof of continuous enforcement. Essential exits remain reachable. |
| P2.3 | Tonight's one-step plan | Extend existing if-then/date planning with a chosen time, activity and person, and a direct Start action. No automatic contact messages or new account/network dependency. |
| P2.4 | Backup confidence | Show a verified backup inventory, omitted/missing audio and locked notes, plus a restore rehearsal that cannot overwrite live history. Keep the current 5 MB format contract until a separately compatible extension is designed. |

Complete a bounded delivery before starting the next. Use separate reviewable
commits/branches for release tooling, protection fixes and visible help entry.
Do not promote or distribute a new APK merely because unit tests pass.

## Required checks

- Run the migration/backup matrix and populated history round trips; retain
  original event IDs, unknowns, settings, PIN behavior and privacy decisions.
- Keep format/analysis, relevant regressions and the full Flutter suite green.
- Run Android compile checks with the compatible Flutter 3.47 toolchain;
  tests and Android builds run sequentially.
- Check the complete diff and candidate version against both main and the beta.
- Before distribution, inspect actual APK version codes and certificates, then
  install over a synthetic legacy/beta installation without clearing data.
- Physical-device protection, screen-off/reboot behavior, launcher widgets,
  and TalkBack acceptance are named gates, not implied by emulator/unit results.

## Starting evidence

The source/screen review is retained locally in
`build/review-20261201/review.html`. The beta has rough-day mode, trigger plans,
quick check-ins, a ten-minute urge timer, weekly recap, doctor PDF, money goals,
private notifications and voice notes already. This queue improves their
connections and reliability. The older TODO/handbook version numbers are
historical and do not override the current code's v18/v13 contracts.

## Delivery record

The first bounded delivery implements P0.1, P0.2 and P1.1. P0.3 passed the
foreground emulator walkthrough; physical background/reboot verification is
still required. P1.2 is next, followed by resumable help and coordinated
reminders. The remaining rows are queued, not implemented.

- `coral/1.8-release-safety` starts at beta commit `65a7797`. Commits `3f48441`,
  `f2eef5f` and `56a9008` contain the release guard, block-route fix and corrected
  test fixtures. Its reserved candidate is `1.8.0-beta.2+26701`.
- `coral/1.8-help-now` builds on that branch. Candidate
  `1.8.0-beta.2+26702` adds the fixed Help now action, responsive header/status/SOS
  layouts, four acceptance tests and a native Help now walkthrough. The only
  recovery-controller change is two formatter-required blank lines.
- Existing features are retained. The block-screen exit now removes the stale
  route and queued native blocks without granting access or disabling policy.
  Fresh requests still block. Help now uses the existing route de-duplication,
  SOS stages and initial breathing period; opening it never resets clean time.
- No schema, event, package, permission, widget, storage or signing configuration
  changed. State v18 and backup v13 readers remain in place; API 24 remains the
  Android minimum. This is compatibility-preserving source work, not proof of
  an upgrade over the phone's actual installation.

### Validation evidence

- Full Flutter suite: **1,384 passed, one skipped** in 48 seconds. The skipped
  real-export test requires `NOLEAN_REAL_EXPORT`; no personal export was supplied.
  Synthetic migration/backup, populated-history, write-failure, authorization,
  lock, widget and regression coverage passed.
- Focused Help now / shell-lock / banner-layout / existing SOS tests:
  **18 passed**. Help stays reachable on all five tabs, duplicate taps open one
  route, a PIN does not gate help, and a 320 × 640 dp screen at 200% text can open
  SOS without layout overflow. Semantics label and minimum hit area are checked.
- Block-screen/host regressions: **34 passed**, including delayed/failed HOME
  replies, pause/resume and a fresh block after return. The delayed/failed-reply
  cases failed before the fix. These are mocked gateway checks; physical
  launcher/service enforcement remains a distribution gate.
- Android profile walkthrough: **passed** on `emulator-5554` (API 37), using
  synthetic recovery state and location. Help now opens/exits SOS; a named 300 m
  zone commits; tiles-off removes the tile layer/attribution; a foreground entry
  opens its alert and SOS. Exits wait for the real breathing minimum. Android's
  notification permission was granted on the test emulator before completion.
- Screen captures were inspected in
  `build/practical-core-20261201/native-help-now/` and
  `build/practical-core-20261201/help-captures/`. These are local, ignored review
  artifacts, not production history.
- Formatting passed for 428 Dart files. Full Flutter analysis and
  `dart analyze --fatal-infos` reported no issues. `git diff --check` passed.
  Candidate version checks passed against freshly fetched `origin/main`,
  `origin/release/1.8.0-beta.1-all-open-prs`, `coral/1.8-release-safety` and fetched
  release tags, with a development build floor of 26701.
- Toolchain: available Flutter **3.47.0 / Dart 3.13.0**, the compatible installed
  3.47 SDK. The exact 3.47.2 patch requested by the SOP is not installed. The
  default Flutter 3.50 SDK is not the release toolchain for this Gradle baseline.
- Debug and release APK builds: **passed**. For the release APK, `aapt` verified
  package `com.nolean.no_lean`,
  version `1.8.0-beta.2`, code `26702`, minimum SDK 24, target SDK 36 and all
  three configured ABIs. `apksigner verify` passed. This local build uses the
  existing Android Debug signing configuration; its certificate has not been
  matched to the installed phone. APK SHA-256:
  `d3f12cac48b2c8fe99225e3f64f206f1cc7de0f86d7d941b9216205e0d358d9c`.
  Local signer certificate SHA-256:
  `e044c94c7435b155825b4bded3159f21536a6f1823cc1a56e1a33fc2c278432b`.

### Branch and release disposition

Both branches are local reviewable work. No PR was created, merged or closed;
existing PRs #25–#45 remain on their current remote branches and the beta
integration line. `main` remains at `53344ff`. No tag or APK was published.
The pre-update user edits remain preserved in stash
`pre-update-local-edits-2026-12-01` (`4e8bd69`).

Before distributing, complete the actual APK/signer inventory, same-signer
in-place legacy/beta upgrade, real launcher/widget entry, physical protection
and screen-off/reboot checks, and TalkBack acceptance in `RELEASING.md`. The
conservative development code floor is not an inventory of the user's phone.

## GitHub publication follow-up — 1 December 2026

The original priority list and validation record above are retained. The user
requested publication of the branches/PRs, TODOs and a GitHub release.

The published `v1.8.0-beta.1` universal APK was downloaded directly from its
GitHub release and verified against GitHub's SHA-256 digest:
`42ae65f79e2dc5d19d5b923112873e1fd17eeb5a26be2aeb610b672c06a44551`.
Its actual code is **22700**, minimum SDK **24**, package `com.nolean.no_lean`.
Its signing certificate is
`7d72b80dfc2af4b523e21c5779b4363f1b5add5b2b419b01ff0361f476390ec5`.
This differs from the local candidate certificate recorded above. The existing
local APK is therefore **not an in-place update** for that published beta and
must not be distributed as one. A larger version code cannot fix the signer.

The original signing keystore is required to publish a compatible APK. No
replacement key, package rename, uninstall, data clear or signing transition is
authorized by this release request. Source/PR/TODO publication can proceed while
the compatible APK and installed-upgrade gates remain open.

The local Git CLI is authenticated as `abhranilpaul-coralerp`, which received a
repository write-permission denial. The connected GitHub account identifies the
owner `abhranilp1998`, but its Git-data write also returned HTTP 403, "Resource
not accessible by integration". The account metadata's push permission does not
grant this integration contents-write access. No remote branch, PR, tag or
release has been created by these failed attempts. Publication needs an
owner-authorized Git connection; the verified local commits remain intact.
