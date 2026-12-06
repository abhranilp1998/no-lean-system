import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../domain/habit.dart';
import 'check_in_editor.dart';
import 'habit_editor.dart';

class HabitCheckInsScreen extends ConsumerStatefulWidget {
  const HabitCheckInsScreen({super.key});
  @override
  ConsumerState<HabitCheckInsScreen> createState() =>
      _HabitCheckInsScreenState();
}

class _HabitCheckInsScreenState extends ConsumerState<HabitCheckInsScreen> {
  String? _selectedDate;
  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final today = ref.watch(sessionProvider).localMoment.dateKey;
    final date = _selectedDate ?? today;
    final habits = workspace.workspace.habits
        .where((h) => h.dueOn(date))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Habit check-ins')),
      body: SafeArea(
        child: PageLayout(
          children: [
            SectionHeading(
              'A moment to check in.',
              subtitle: '$date${date == today ? " · Today" : ""}',
            ),
            TextButton(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: calendarDate(
                    date.compareTo(today) > 0
                        ? today
                        : date.compareTo(shiftDay(today, -6)) < 0
                        ? shiftDay(today, -6)
                        : date,
                  ),
                  firstDate: calendarDate(shiftDay(today, -6)),
                  lastDate: calendarDate(today),
                );
                if (picked != null && mounted) {
                  setState(() => _selectedDate = dayKey(picked));
                }
              },
              child: const Text('Choose check-in date'),
            ),
            const Text(
              'Today and the previous six days can be corrected. A blank day is not logged, not a success or a failure.',
            ),
            if (habits.isEmpty)
              const InfoCard(
                title: 'Nothing planned for this date',
                body: 'Only habits scheduled for this date appear. New habits begin on the day you create them.',
              ),
            for (final habit in habits)
              Builder(
                builder: (context) {
                  final record = workspace.workspace.checkIns
                      .where((c) => c.habitId == habit.id && c.date == date)
                      .firstOrNull;
                  return InfoCard(
                    title: habit.versionOn(date)!.title,
                    body: record == null
                        ? 'Not logged'
                        : '${outcomeLabel(record.outcome)}${record.note.isEmpty ? "" : "\n${record.note}"}',
                    action: FilledButton(
                      onPressed: workspace.demoEnabled || workspace.isSaving
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => CheckInEditor(
                                  habitId: habit.id,
                                  date: date,
                                ),
                              ),
                            ),
                      child: Text(
                        record == null ? 'Check in' : 'Edit check-in',
                      ),
                    ),
                  );
                },
              ),
            if (!workspace.demoEnabled)
              OutlinedButton(
                onPressed:
                    workspace.isSaving ||
                        workspace.workspace.habits.length >= 100
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const HabitEditor(),
                        ),
                      ),
                child: const Text('Add a habit'),
              ),
          ],
        ),
      ),
    );
  }
}

class TodayHabits extends ConsumerWidget {
  const TodayHabits({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider);
    if (workspace.demoEnabled) return const SizedBox.shrink();
    final today = ref.watch(sessionProvider).localMoment.dateKey;
    final due = workspace.workspace.habits
        .where((h) => h.dueOn(today))
        .toList();
    final logged = workspace.workspace.checkIns
        .where((c) => c.date == today)
        .length;
    return InfoCard(
      title: 'Your habits today',
      body: workspace.workspace.habits.isEmpty
          ? 'Start with one small action. Habit check-ins are separate from focus sessions.'
          : '${due.length} planned · $logged logged\nUnlogged habits stay unknown.',
      icon: Icons.check_circle_outline,
      action: FilledButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const HabitCheckInsScreen()),
        ),
        child: const Text('Habit check-ins'),
      ),
    );
  }
}
