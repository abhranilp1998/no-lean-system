import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../../demo/demo_workspace.dart';
import '../../planning/application/workspace_controller.dart';
import '../../sessions/presentation/session_screen.dart';

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(workspaceProvider);
    return PageLayout(
      children: [
        const SectionHeading(
          'Notice what helps.',
          subtitle: 'A record of your efforts, with room to reflect.',
        ),
        if (controller.demoEnabled) ...[
          const Text(DemoWorkspace.period),
          InfoCard(
            title: '${DemoWorkspace.sessions.length} sample sessions',
            body:
                '${DemoWorkspace.totalMinutes} minutes of sample session time. '
                'Elapsed session time does not measure concentration.',
            icon: Icons.timelapse_rounded,
          ),
          for (final session in DemoWorkspace.sessions)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.day,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Text('${session.profile} · ${session.minutes} minutes'),
                    const SizedBox(height: 4),
                    const Text('Sample completed session'),
                  ],
                ),
              ),
            ),
        ] else if (controller.workspace.sessions.isNotEmpty) ...[
          for (final session in controller.workspace.sessions.reversed)
            InfoCard(
              title: session.title,
              body:
                  '${session.state.name} · ${sessionTime(session.accumulatedMs)} saved session time\n${session.reflection == null ? "No reflection recorded" : "Reflection: ${session.reflection!.helpfulness}"}',
              action: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SessionScreen(sessionId: session.id),
                  ),
                ),
                child: Text(
                  session.isActive ? 'Open session' : 'View / reflect',
                ),
              ),
            ),
        ] else ...[
          const InfoCard(
            title: 'A fresh start',
            body:
                'No activity has been recorded. Saving a plan does not '
                'count as completing a session. Start a session from '
                'Plans when you are ready.',
            icon: Icons.insights_outlined,
          ),
          TextButton(
            onPressed: controller.isSaving
                ? null
                : () => controller.setDemo(true),
            child: const Text('Preview sample progress'),
          ),
        ],
      ],
    );
  }
}
