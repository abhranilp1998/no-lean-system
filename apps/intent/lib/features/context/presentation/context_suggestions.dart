import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../../sessions/presentation/session_setup_screen.dart';
import '../application/place_controller.dart';
import '../domain/place_observation.dart';
import 'context_rules_screen.dart';

class ContextSuggestions extends ConsumerWidget {
  const ContextSuggestions({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider);
    final session = ref.watch(sessionProvider);
    final places = ref.watch(placeProvider);
    if (workspace.demoEnabled) return const SizedBox.shrink();
    final reasons = <String, List<String>>{};
    for (final rule in workspace.workspace.schedules) {
      if (rule.occurrence(session.localMoment) != null) {
        reasons
            .putIfAbsent(rule.goalId, () => [])
            .add('Schedule: ${rule.name}');
      }
    }
    if (workspace.workspace.placeSuggestionsEnabled && session.now != null) {
      for (final place in workspace.workspace.places) {
        if (presenceAt(place, places.observation, session.now!) ==
            PlacePresence.inside) {
          reasons
              .putIfAbsent(place.goalId, () => [])
              .add('Nearby: ${place.name}');
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (session.owners.isNotEmpty ||
            workspace.workspace.schedulesArmed) ...[
          InfoCard(
            title: session.protectionLabel,
            body: session.owners.isEmpty
                ? 'Schedules are armed for their next window.'
                : 'Matching owners:\n${session.owners.map((owner) => owner.name).join('\n')}',
            action: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const ContextRulesScreen(),
                ),
              ),
              child: const Text('Manage context rules'),
            ),
          ),
          const SizedBox(height: 16),
        ],
        for (final entry in reasons.entries) ...[
          InfoCard(
            title:
                'Ready for ${workspace.workspace.goals.firstWhere((goal) => goal.id == entry.key).title}?',
            body: entry.value.join('\n'),
            action: FilledButton(
              onPressed:
                  workspace.workspace.activeSession != null ||
                      workspace.isSaving
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => SessionSetupScreen(goalId: entry.key),
                      ),
                    ),
              child: const Text('Review suggested session'),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}
