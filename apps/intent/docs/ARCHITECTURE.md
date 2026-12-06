# Intent architecture

## Product boundary

Intent helps people prepare a focus or habit intention, act on it in relevant
contexts, and reflect on what helped. Phase 1 implements planning and a
read-only sample experience. It does not implement sessions or enforcement.

Intent is a standalone Flutter application under `apps/intent`, not a runtime
mode of NO LEAN. It does not import `package:no_lean`, link its native classes,
read its files, register its widgets, or use its platform channels. See
[ADR 0001](decisions/0001-independent-app.md).

## Current composition

```mermaid
flowchart TD
  Main[main.dart / ProviderScope] --> App[IntentApp / startup status]
  App --> Shell[IntentShell / four destinations]
  Shell --> Screens[Today / Plans / Progress / Settings]
  Screens --> Controller[WorkspaceController]
  Controller --> Domain[IntentWorkspace / IntentGoal / FocusProfile]
  Controller --> Repository[WorkspaceRepository interface]
  Repository --> Files[FileWorkspaceRepository / Intent sandbox]
  Controller --> Demo[DemoWorkspace / in-memory fixtures only]
```

| Path | Responsibility |
| --- | --- |
| `lib/main.dart` | Flutter initialization and provider scope only. |
| `lib/app/` | App composition, startup states, and navigation. |
| `lib/core/` | Intent-owned visual tokens and presentation primitives. |
| `lib/features/planning/domain/` | Validated plans and portable v1 workspace representation. |
| `lib/features/planning/application/` | Load state, serialized mutations, demo selection, commit notification. |
| `lib/features/planning/data/` | Repository interface and local file adapter. |
| `lib/features/*/presentation/` | Screens and intention editor. |
| `lib/demo/` | Deterministic synthetic records for explicit preview. |

Riverpod injects the repository; the controller does not depend on widgets.
The domain has no Flutter, Android, or storage imports. Tests inject memory
repositories or temporary support directories.

## Local data contract

- Android application ID and namespace: `dev.abhranilpaul.intent`.
- Dart package: `intent`.
- State: `<Intent application-support directory>/intent/workspace.json`.
- Previous committed state: the sibling `previous.json`.
- Format: `product: intent`, `version: 1`, `goals`, and `profiles`.
- App version: independently declared in this app's `pubspec.yaml`.
- No shared preferences, secure-storage entries, authentication keys, or
  recovery-state migrations are used by Phase 1.

Goals reference profiles by stable UUID. The parser validates field types,
limits, unique IDs, and references. A plan is not an activity record. No completed
sessions, streaks, or productivity claims are generated from saving a plan.

An absent workspace opens empty without seeding or writing. A damaged,
foreign, or unsupported workspace opens a non-editable error screen. The
current file is never silently replaced with previous/default content.

Controller mutations are serialized and committed to memory only after storage
success. The file adapter flushes a unique staging file, verifies its content,
and renames it into place. The previous commit is retained before replacement.
Failed operations leave committed in-memory state unchanged and allow retry.
Phase 1 has one writer and no background callbacks. This is not a general
multi-process transactional store; transactional persistence is a later gate.

## Demo isolation

Demo mode starts off. Enabling it switches the controller's visible workspace
to fixed in-memory fixtures; personal plans remain stored separately. Editing
is rejected at the controller boundary while preview is active. Preview is not
persisted and ends after process restart. A banner labels every destination,
and sample progress includes its fixed example week.

Demo progress is a separate fixture type, not real session history. It cannot
be imported or counted as personal activity. Sample total: four sessions,
170 minutes. Elapsed session time is not evidence of concentration.

## Android boundary

The native activity is a plain `FlutterActivity`. Phase 1 registers no custom
services, receivers, app widgets, app-monitoring channels, or geofences.
There are no usage, location, notification, overlay, microphone, or biometric
permissions. Debug/profile use Flutter's normal Internet permission for tools;
the release manifest does not request Internet. Android backup/device-transfer
rules exclude Intent data. Phase 1 provides no portable backup or encryption of
the whole workspace; uninstalling Intent can lose its local plans.

## Extraction strategy

Keep NO LEAN unchanged. In Phase 2, introduce focused session and restriction
gateways in Intent. Extract a shared library only after a concrete adapter has
been generalized and contract-tested; do not add an umbrella recovery
controller as an Intent dependency.

Future boundaries are sessions, context/rules, interventions, journal, insights,
and platform integration. Their interfaces should not be created as empty
frameworks ahead of a working user journey. Native enforcement will require a
versioned configuration contract, acknowledgement, and explicit degraded states.

No backend is required for the first usable product. Optional synchronization
would be a separate design with authentication, conflict and deletion rules.
