# Intent roadmap and readiness

Updated 7 December 2026. Target distribution is **GitHub APK sideloading**.
A Play Store submission is not a prerequisite for this roadmap.

## Where we are now

| Milestone | Current state | Before promotion |
| --- | --- | --- |
| Product definition | Intent: focus and habit companion; [purpose/problems](PRODUCT.md) documented | Keep claims aligned with implemented behavior. |
| Phase 1 foundation | Delivered at `5336aed`; independent identity/storage, plans, four tabs, isolated demo | Preserve v1 data in Phase 2 upgrades. |
| Phase 2 focus journey | Implemented on the same rehaul branch; sessions, restrictions, one-app breaks, reflection | See [PHASE_2.md](PHASE_2.md) for measured verification and open device gates. |
| GitHub sideload alpha | Local builds; no remote release published by this work | Stable signing, installed-upgrade checks, artifact inventory and truthful release notes. |
| Production sideload release | Not promoted | Complete reliability, data ownership, accessibility and physical-device matrix below. |

## Phase 2 acceptance

- One manually started session, fixed intention/profile/app snapshot.
- Start, pause, resume, finish, cancel; persistence and process restart.
- Selected-app overlay through Intent's own native gateway/service.
- Essential apps and NO LEAN excluded; Home and access settings remain reachable.
- One-app timed grants, reason, early end, exact expiry and reboot boundary.
- Optional saved reflection; recorded timer time is not concentration.
- v1 read compatibility, immutable migration source and failure-safe commits.
- Visible permission/service/apply failures and retry; no silent protection claim.

Automated coverage and emulator observations do not close all physical gates.

## Next: GitHub sideload alpha hardening

1. Test a same-signer in-place upgrade from the Phase 1 APK with populated
   Intent plans. Never clear data or force downgrade. Recovery data is excluded.
2. Verify start, background selected-app entry, break expiry, screen-off/unlock,
   task dismissal, force-stop/reopen, access revocation and essential exits.
3. Verify offline start/finish, save failures, future/corrupt workspace handling,
   reflection retry and v1→v2 preservation.
4. Complete TalkBack, 200% text, keyboard visibility and reduced-motion checks.
5. Choose and protect Intent's long-term signing strategy before wider sharing.
   Do not silently replace the current signer for existing installations.
6. Record package, version/build, commit, hash, certificate and device matrix.
   Publish a clearly labeled GitHub prerelease only when authorized.

## Phase 3 — context rules

Recurring weekday/overnight schedules, optional place suggestions, observation
freshness and unknown states, explicit rule explanations, overlapping-plan
ownership, reminder coordination, energy testing and deeper native recovery.
Location remains opt-in. A current session is Phase 2's context; location and
schedule automation must not be claimed before this phase.

## Phase 4 — habits and reflection

Explicit habit check-ins, versioned plan editing/archive, activity history and
weekly recap, descriptive pattern summaries with sample sizes, and evidence-aware
progress. No inference that an unlogged day was successful.

## Before production sideload releases

- [ ] Validated user-controlled backup/restore and restore rehearsal.
- [ ] Physical-device matrix (minimum API 24, permission-era APIs, current target,
      and at least one OEM with aggressive background management).
- [ ] Energy/battery and long-session/background reliability measurements.
- [ ] TalkBack and complete large-text/system-accessibility acceptance.
- [ ] Same-signer populated Intent upgrade plus rollback-as-higher-build procedure.
- [ ] Privacy documentation, retention/deletion controls and export expectations.
- [ ] Stable protected signing/backup process and repeatable release checks.
- [ ] Versioned GitHub release artifacts and complete known-limitations notes.

See [RELEASING.md](RELEASING.md). Accounts, cloud sync, AI coaching, enterprise
monitoring, social features, clinical content and recovery-history conversion
remain outside this scope.
