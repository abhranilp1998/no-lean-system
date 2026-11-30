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
