import '../../habits/presentation/habit_check_ins_screen.dart';
import '../../context/presentation/context_suggestions.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/presentation/session_screen.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key, required this.onOpenPlans});
  final VoidCallback onOpenPlans;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(workspaceProvider);
    final goals = controller.workspace.goals;
    return PageLayout(
      children: [
        const SectionHeading(
          'Make space for what matters.',
          subtitle: 'A little intention. A little less autopilot.',
        ),
        const TodayHabits(),
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.spa_outlined, size: 42),
                const SizedBox(height: 24),
                Text(
                  goals.isEmpty
                      ? 'What would you like to make room for?'
                      : goals.first.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  goals.isEmpty
                      ? 'Start with one intention: study, create, read, or take '
                            'time for something you care about.'
                      : goals.first.reason.isEmpty
                      ? 'A small, repeatable step toward something that matters.'
                      : goals.first.reason,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onOpenPlans,
                  child: Text(
                    goals.isEmpty
                        ? 'Plan your first intention'
                        : 'View your plans',
                  ),
                ),
              ],
            ),
          ),
        ),
        const ContextSuggestions(),
        const InfoCard(
          title: 'Your pace. Your choices.',
          body:
              'Prepare a manageable plan and a reason to return to it. '
              'Progress begins with choosing what matters to you.',
          icon: Icons.explore_outlined,
        ),
        if (controller.workspace.activeSession case final session?)
          InfoCard(
            title: 'Your session is in progress',
            body: 'Open your session to see the timer, take a break, or finish and reflect.',
            action: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SessionScreen(sessionId: session.id),
                ),
              ),
              child: const Text('View session details'),
            ),
          ),
        if (!controller.demoEnabled &&
            controller.workspace.activeSession == null &&
            !controller.workspace.schedulesArmed)
          TextButton(
            onPressed: controller.isSaving
                ? null
                : () => controller.setDemo(true),
            child: const Text('Explore a sample workspace'),
          ),
      ],
    );
  }
}
