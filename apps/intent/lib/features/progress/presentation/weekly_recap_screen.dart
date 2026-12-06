import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../habits/domain/habit.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../../sessions/domain/focus_session.dart';
import '../../sessions/presentation/session_screen.dart';
import '../domain/weekly_recap.dart';

class WeeklyRecapScreen extends ConsumerStatefulWidget {
  const WeeklyRecapScreen({super.key});
  @override
  ConsumerState<WeeklyRecapScreen> createState() => _WeeklyRecapScreenState();
}

class _WeeklyRecapScreenState extends ConsumerState<WeeklyRecapScreen> {
  String? _week;
  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final today = ref.watch(sessionProvider).localMoment.dateKey;
    final current = weekStart(today);
    final start = _week == null || _week!.compareTo(current) > 0
        ? current
        : _week!;
    final recap = WeeklyRecap(
      workspace: workspace.workspace,
      start: start,
      today: today,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly recap')),
      body: SafeArea(
        child: PageLayout(
          children: [
            SectionHeading(
              'A week in perspective.',
              subtitle:
                  '${recap.start} – ${recap.end}\n${start == current ? "Week in progress · through $today" : "Past week"}',
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: start.compareTo('1900-01-08') <= 0
                      ? null
                      : () => setState(() => _week = shiftDay(start, -7)),
                  child: const Text('Previous week'),
                ),
                OutlinedButton(
                  onPressed: start == current
                      ? null
                      : () => setState(() => _week = shiftDay(start, 7)),
                  child: const Text('Next week'),
                ),
                TextButton(
                  onPressed: start == current
                      ? null
                      : () => setState(() => _week = null),
                  child: const Text('Current week'),
                ),
              ],
            ),
            InfoCard(
              title: 'Habit records',
              body:
                  '${recap.logged} logged / ${recap.planned} planned dates so far\n${recap.notLogged} not logged\nFuture dates are excluded. Unlogged dates are unknown, not successes or failures.',
              icon: Icons.check_circle_outline,
            ),
            for (final row in recap.habits)
              InfoCard(
                title:
                    (row.habit.versionOn(
                              recap.end.compareTo(today) > 0
                                  ? today
                                  : recap.end,
                            ) ??
                            row.habit.versions.first)
                        .title,
                body:
                    '${row.done} done · ${row.partial} partly · ${row.skipped} skipped\n${row.logged} logged / ${row.planned} planned dates · ${row.notLogged} not logged\nCounts use the plan that applied on each date.',
              ),
            InfoCard(
              title: 'Focus sessions',
              body:
                  '${recap.sessions.length} ended sessions\n${recap.outcomeCount(FocusState.ended)} finished · ${recap.outcomeCount(FocusState.cancelled)} cancelled · ${recap.outcomeCount(FocusState.interrupted)} interrupted\n${sessionTime(recap.sessionMs)} recorded session time\nActive/paused sessions are excluded. Each ended session belongs to its end date in the current device timezone. This is timer time, not measured concentration.',
              icon: Icons.timelapse,
            ),
            InfoCard(
              title: 'Reflections, with context',
              body:
                  '${recap.reflectionCount} reflections / ${recap.sessions.length} ended sessions\n${recap.helpfulnessCount("helpful")} helpful · ${recap.helpfulnessCount("mixed")} mixed · ${recap.helpfulnessCount("unhelpful")} unhelpful · ${recap.helpfulnessCount("unsure")} unsure\n${recap.sessions.length - recap.reflectionCount} without a reflection\nThese are self-reported observations. Missing reflections stay unknown.',
            ),
            const Text(
              'This recap is calculated from saved records when you view it. Corrections update the recap; it is not an immutable report or a productivity score.',
            ),
          ],
        ),
      ),
    );
  }
}
