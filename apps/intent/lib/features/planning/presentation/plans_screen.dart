import '../../habits/presentation/habits_screen.dart';
import '../../context/presentation/context_rules_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../application/workspace_controller.dart';
import 'intention_editor.dart';
import '../../sessions/presentation/session_setup_screen.dart';

class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(workspaceProvider);
    final workspace = controller.workspace;
    return PageLayout(
      children: [
        const SectionHeading(
          'Small plans. Meaningful space.',
          subtitle:
              'Choose what you want to return to, and a pace you can keep.',
        ),
        if (!controller.demoEnabled)
          FilledButton(
            onPressed: controller.isSaving
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const IntentionEditor(),
                    ),
                  ),
            child: const Text('Add an intention'),
          ),
        if (!controller.demoEnabled)
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const HabitsScreen()),
            ),
            child: const Text('Manage habits'),
          ),
        if (workspace.goals.isEmpty)
          const InfoCard(
            title: 'One intention is enough to begin',
            body:
                'Try reading, studying, or making progress on a personal '
                'project. Your plans stay on this device.',
            icon: Icons.bookmark_add_outlined,
          ),
        for (final goal in workspace.goals)
          InfoCard(
            title: goal.title,
            body: [
              if (goal.reason.isNotEmpty) goal.reason,
              '${workspace.profiles.firstWhere((profile) => profile.id == goal.profileId).durationMinutes} minutes per session · ${goal.sessionsPerWeek} sessions per week',
            ].join('\n\n'),
            icon: Icons.flag_outlined,
            action: controller.demoEnabled
                ? null
                : FilledButton(
                    onPressed:
                        controller.isSaving || workspace.activeSession != null
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  SessionSetupScreen(goalId: goal.id),
                            ),
                          ),
                    child: const Text('Prepare focus session'),
                  ),
          ),
        if (!controller.demoEnabled)
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const ContextRulesScreen(),
              ),
            ),
            child: const Text('Context rules'),
          ),
      ],
    );
  }
}
