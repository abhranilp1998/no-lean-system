# ADR 0001: independent app within the existing repository

- Status: accepted for Phase 1.
- Date: 6 December 2026.
- Branch: `coral/intent-rehaul-phase-1`.

## Context

The user authorized a focus-and-habit revamp while explicitly requiring the
existing app and its data to remain untouched. NO LEAN has existing package,
signing, state, backup, widget, and native-service contracts.

## Decision

Create a self-contained Flutter package at `apps/intent/`, with the Android
application ID `dev.abhranilpaul.intent`. Keep root `lib`, `android`, `pubspec`,
assets, versioning and recovery readers unchanged. Use a separate entry point,
dependency lockfile, build output, Android sandbox, and Intent-only file format.

Do not introduce product flavors into the current Android application or make
the existing controller choose its behavior from a runtime product flag.

## Consequences

- Both packages can be installed concurrently. Intent is never an update to
  `com.nolean.no_lean`; do not uninstall, clear, or replace NO LEAN to try it.
- The new app starts empty and does not discover or migrate recovery history.
- The new app has an independent version/build sequence starting at
  `0.1.0-dev.1+1`; root release tooling still applies only to NO LEAN.
- Some scaffolding is duplicated. Reviewed, genuinely reusable components can
  become shared packages later, with regression tests for each consumer.
- Root and Intent dependency resolution, tests, builds, and generated files
  must remain independently scoped.
- No existing signing key is required for a local Intent preview. Its generated
  release configuration currently uses a debug key and is not a store release.
- Package isolation is structural; coexistence must also be checked on a
  disposable emulator/device before claiming installed-app acceptance.

## Evidence

`test/app_isolation_test.dart` checks the identity and absence of recovery
imports/components. Repository tests keep a sibling synthetic recovery file
byte-identical while creating and updating Intent state. The Phase 1 delivery
record separately tracks actual APK and device verification.
