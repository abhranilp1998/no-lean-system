import '../domain/place_observation.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../application/context_controller.dart';
import '../application/place_controller.dart';
import '../domain/context_rules.dart';
import 'schedule_editor.dart';
import 'place_editor.dart';

Future<void> contextAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is StateError
                ? error.message.toString()
                : 'Could not save. Existing plans are unchanged. Please retry.',
          ),
        ),
      );
    }
  }
}

class ContextRulesScreen extends ConsumerWidget {
  const ContextRulesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider);
    final sessions = ref.watch(sessionProvider);
    final places = ref.watch(placeProvider);
    final controller = ref.read(contextRulesProvider);
    final state = workspace.workspace;
    final editable = !workspace.demoEnabled && !workspace.isSaving;
    return Scaffold(
      appBar: AppBar(title: const Text('Context rules')),
      body: SafeArea(
        child: PageLayout(
          children: [
            const SectionHeading(
              'Plans that fit your day.',
              subtitle: 'Schedules can protect apps independently. Places only suggest a session; you choose whether to start.',
            ),
            InfoCard(
              title: sessions.protectionLabel,
              body: sessions.owners.isEmpty
                  ? 'No restriction owners match right now. Armed future schedules keep a visible service ready.'
                  : sessions.owners
                        .map(
                          (owner) =>
                              '${owner.name} · ${owner.packages.length} apps',
                        )
                        .join('\n'),
              action: TextButton(
                onPressed: sessions.sync,
                child: const Text('Refresh / retry protection'),
              ),
            ),
            FilledButton(
              onPressed:
                  editable &&
                      state.goals.isNotEmpty &&
                      state.schedules.length < 20
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const ScheduleEditor(),
                      ),
                    )
                  : null,
              child: const Text('Add recurring schedule'),
            ),
            if (state.goals.isEmpty)
              const Text('Add an intention in Plans first.'),
            for (final rule in state.schedules)
              InfoCard(
                title: rule.name,
                body:
                    '${(rule.weekdays.toList()..sort()).map((day) => ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1]).join(', ')} · ${clockLabel(rule.startMinute)}–${clockLabel(rule.endMinute)}${rule.startMinute > rule.endMinute ? " (overnight)" : ""}\n${rule.apps.length} apps · ${rule.enabled ? "enabled" : "disabled"}\n${rule.occurrence(sessions.localMoment) != null
                        ? "Matching now"
                        : rule.occurrence(sessions.localMoment, includeSkipped: true) != null
                        ? "This occurrence is skipped"
                        : "Not matching now"}',
                action: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      title: const Text('Enable schedule'),
                      value: rule.enabled,
                      onChanged: editable
                          ? (value) => contextAction(
                              context,
                              () => controller.enableSchedule(rule, value),
                            )
                          : null,
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: editable
                              ? () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => ScheduleEditor(rule: rule),
                                  ),
                                )
                              : null,
                          child: const Text('Edit schedule'),
                        ),
                        if (rule.occurrence(sessions.localMoment) != null)
                          TextButton(
                            onPressed: editable
                                ? () => contextAction(
                                    context,
                                    () => controller.skipOccurrence(rule),
                                  )
                                : null,
                            child: const Text('Skip this occurrence'),
                          ),
                        if (rule.skippedDate != null &&
                            rule.skippedDate ==
                                rule.occurrence(
                                  sessions.localMoment,
                                  includeSkipped: true,
                                ))
                          TextButton(
                            onPressed: editable
                                ? () => contextAction(
                                    context,
                                    () => controller.saveSchedule(
                                      rule.change(clearSkip: true),
                                    ),
                                  )
                                : null,
                            child: const Text('Resume this occurrence'),
                          ),
                        TextButton(
                          onPressed: editable
                              ? () async {
                                  if (await confirmRemoval(
                                        context,
                                        rule.name,
                                      ) &&
                                      context.mounted) {
                                    await contextAction(
                                      context,
                                      () => controller.deleteSchedule(rule.id),
                                    );
                                  }
                                }
                              : null,
                          child: const Text('Delete schedule'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            const InfoCard(
              title: 'Independent ownership',
              body: 'An app stays restricted while any matching owner protects it. Pausing or finishing a session leaves schedules active. A session break does not bypass a schedule. Days refer to the window’s starting day; times follow this device’s local clock. Schedule activation may take up to about five seconds while the service is running.',
            ),
            SwitchListTile(
              title: const Text('Optional place suggestions'),
              subtitle: const Text(
                'Foreground checks only, with your access. No background tracking or automatic restrictions.',
              ),
              value: state.placeSuggestionsEnabled,
              onChanged: editable
                  ? (value) => contextAction(context, () async {
                      await controller.setPlacesEnabled(value);
                      if (value) await places.requestAccess();
                    })
                  : null,
            ),
            if (state.placeSuggestionsEnabled)
              InfoCard(
                title: 'Nearby places',
                body: places.message,
                action: Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: places.checking ? null : places.requestAccess,
                      child: const Text('Location access'),
                    ),
                    TextButton(
                      onPressed: places.checking ? null : places.refresh,
                      child: Text(
                        places.checking ? 'Checking…' : 'Check nearby places',
                      ),
                    ),
                  ],
                ),
              ),
            FilledButton(
              onPressed:
                  editable && state.goals.isNotEmpty && state.places.length < 20
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const PlaceEditor(),
                      ),
                    )
                  : null,
              child: const Text('Add a place'),
            ),
            for (final place in state.places)
              InfoCard(
                title: place.name,
                body:
                    '${place.radiusMeters.round()} m radius · saved on this device\nPresence: ${state.placeSuggestionsEnabled && sessions.now != null ? presenceAt(place, places.observation, sessions.now!).name : "not checked"}',
                action: Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: editable
                          ? () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => PlaceEditor(place: place),
                              ),
                            )
                          : null,
                      child: const Text('Edit place'),
                    ),
                    TextButton(
                      onPressed: editable
                          ? () async {
                              if (await confirmRemoval(context, place.name) &&
                                  context.mounted) {
                                await contextAction(
                                  context,
                                  () => controller.deletePlace(place.id),
                                );
                              }
                            }
                          : null,
                      child: const Text('Delete place'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirmRemoval(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove $name?'),
        content: const Text(
          'This removes only this context rule. Your intentions and session history stay unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    ) ??
    false;
