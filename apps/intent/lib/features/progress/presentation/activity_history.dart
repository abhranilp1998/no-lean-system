import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../habits/domain/habit.dart';
import '../../habits/presentation/check_in_editor.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../../sessions/presentation/session_screen.dart';
import '../domain/activity.dart';
import '../domain/weekly_recap.dart';
import 'weekly_recap_screen.dart';

class ActivityHistory extends ConsumerStatefulWidget {
  const ActivityHistory({super.key});
  @override
  ConsumerState<ActivityHistory> createState() => _ActivityHistoryState();
}

class _ActivityHistoryState extends ConsumerState<ActivityHistory> {
  ActivityKind _kind = ActivityKind.all;
  String _period = 'All dates';
  int _shown = 50;
  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider).workspace;
    final today = ref.watch(sessionProvider).localMoment.dateKey;
    final start = weekStart(today);
    final from = _period == 'This week'
        ? start
        : _period == 'Previous week'
        ? shiftDay(start, -7)
        : null;
    final through = _period == 'This week'
        ? today
        : _period == 'Previous week'
        ? shiftDay(start, -1)
        : null;
    final entries = activityHistory(
      workspace,
      kind: _kind,
      from: from,
      through: through,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const WeeklyRecapScreen()),
          ),
          child: const Text('Open weekly recap'),
        ),
        const SizedBox(height: 20),
        const SectionHeading(
          'Activity history',
          subtitle: 'Saved sessions and habit check-ins. Plans and schedule matches are not completed activity.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final kind in ActivityKind.values)
              ChoiceChip(
                label: Text(switch (kind) {
                  ActivityKind.all => 'All activity',
                  ActivityKind.habits => 'Habits',
                  ActivityKind.sessions => 'Sessions',
                }),
                selected: _kind == kind,
                onSelected: (_) => setState(() {
                  _kind = kind;
                  _shown = 50;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _period,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'History dates'),
          items: [
            for (final period in ['All dates', 'This week', 'Previous week'])
              DropdownMenuItem(value: period, child: Text(period)),
          ],
          onChanged: (value) => setState(() {
            _period = value!;
            _shown = 50;
          }),
        ),
        const SizedBox(height: 16),
        if (entries.isEmpty)
          const Text('No saved activity matches these filters.'),
        for (final entry in entries.take(_shown))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Builder(
              builder: (context) {
                final session = entry.session;
                if (session != null) {
                  return InfoCard(
                    title: session.title,
                    body:
                        '${entry.date} · ${session.state.name} · ${sessionTime(session.accumulatedMs)} saved session time\n${session.breaks.length} deliberate breaks\n${session.reflection == null ? "No reflection recorded" : "Reflection: ${session.reflection!.helpfulness}"}',
                    action: TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => SessionScreen(sessionId: session.id),
                        ),
                      ),
                      child: Text(
                        session.isActive ? 'Open session' : 'View / reflect',
                      ),
                    ),
                  );
                }
                final record = entry.checkIn!;
                final habit = workspace.habits.firstWhere(
                  (h) => h.id == record.habitId,
                );
                final version = habit.versions[record.planRevision - 1];
                return InfoCard(
                  title: version.title,
                  body:
                      '${record.date} · ${outcomeLabel(record.outcome)}\nHabit check-in · plan version ${record.planRevision}${record.note.isEmpty ? "" : "\n${record.note}"}',
                  icon: Icons.check_circle_outline,
                  action: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            CheckInEditor(habitId: habit.id, date: record.date),
                      ),
                    ),
                    child: const Text('View check-in'),
                  ),
                );
              },
            ),
          ),
        if (entries.length > _shown)
          OutlinedButton(
            onPressed: () => setState(() => _shown += 50),
            child: Text('Show more (${entries.length - _shown} remaining)'),
          ),
      ],
    );
  }
}
