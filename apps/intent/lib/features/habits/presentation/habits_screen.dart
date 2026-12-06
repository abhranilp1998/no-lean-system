import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../context/presentation/context_rules_screen.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../application/habit_controller.dart';
import '../domain/habit.dart';
import 'habit_editor.dart';
import 'habit_check_ins_screen.dart';

class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider);
    final today = ref.watch(sessionProvider).localMoment.dateKey;
    final editable = !workspace.demoEnabled && !workspace.isSaving;
    final habits = [...workspace.workspace.habits]
      ..sort((a, b) {
        final archived = (a.archivedFrom != null ? 1 : 0).compareTo(
          b.archivedFrom != null ? 1 : 0,
        );
        return archived != 0
            ? archived
            : a.versions.last.title.compareTo(b.versions.last.title);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Habits')),
      body: SafeArea(
        child: PageLayout(
          children: [
            const SectionHeading(
              'Small actions, honest records.',
              subtitle: 'Check in on planned days. Unlogged days stay unknown.',
            ),
            FilledButton(
              onPressed: editable && habits.length < 100
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const HabitEditor(),
                      ),
                    )
                  : null,
              child: const Text('Add a habit'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const HabitCheckInsScreen(),
                ),
              ),
              child: const Text('Habit check-ins'),
            ),
            if (habits.isEmpty)
              const Text(
                'No habits yet. Start with one small action you can repeat.',
              ),
            for (final habit in habits)
              InfoCard(
                title: habit.versions.last.title,
                body:
                    '${(habit.versions.last.weekdays.toList()..sort()).map((d) => weekdayNames[d - 1]).join(', ')}\n${habit.archivedFrom != null
                        ? "Archived from ${habit.archivedFrom}. History is retained."
                        : habit.versions.last.effectiveFrom.compareTo(today) > 0
                        ? "Updated plan starts ${habit.versions.last.effectiveFrom}. Today keeps its previous plan."
                        : "Active plan · version ${habit.versions.last.revision}"}',
                action: habit.archivedFrom != null
                    ? null
                    : Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: editable
                                ? () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => HabitEditor(habit: habit),
                                    ),
                                  )
                                : null,
                            child: const Text('Edit habit'),
                          ),
                          TextButton(
                            onPressed: editable
                                ? () async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (context) => AlertDialog(
                                        title: const Text(
                                          'Archive from tomorrow?',
                                        ),
                                        content: const Text(
                                          'Today and earlier check-ins stay available. This habit will stop appearing on future dates. Archived habits remain in history.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context, false),
                                            child: const Text('Keep habit'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context, true),
                                            child: const Text('Archive habit'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true && context.mounted) {
                                      await contextAction(
                                        context,
                                        () => ref
                                            .read(habitProvider)
                                            .archive(habit.id),
                                      );
                                    }
                                  }
                                : null,
                            child: const Text('Archive habit'),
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
