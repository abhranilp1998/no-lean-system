import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/planning/application/workspace_controller.dart';
import '../features/planning/presentation/plans_screen.dart';
import '../features/progress/presentation/progress_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/today/presentation/today_screen.dart';
import '../features/sessions/presentation/session_screen.dart';

class IntentShell extends ConsumerStatefulWidget {
  const IntentShell({super.key});

  @override
  ConsumerState<IntentShell> createState() => _IntentShellState();
}

class _IntentShellState extends ConsumerState<IntentShell> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(workspaceProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Intent'),
        actions: [
          IconButton(
            onPressed: () => setState(() => _selected = 3),
            tooltip: controller.demoEnabled
                ? 'Demo preview settings'
                : 'On-device storage settings',
            icon: Icon(
              controller.demoEnabled
                  ? Icons.visibility_outlined
                  : Icons.offline_bolt_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (controller.demoEnabled)
              Material(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Sample data · Your plans are unchanged.'),
                      TextButton(
                        onPressed: () => controller.setDemo(false),
                        child: const Text('Exit preview'),
                      ),
                    ],
                  ),
                ),
              ),
            if (controller.workspace.activeSession case final session?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SessionScreen(sessionId: session.id),
                    ),
                  ),
                  child: const Text('Open active session'),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: _selected,
                children: [
                  TodayScreen(onOpenPlans: () => setState(() => _selected = 1)),
                  const PlansScreen(),
                  const ProgressScreen(),
                  const SettingsScreen(),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
        onDestinationSelected: (index) => setState(() => _selected = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.wb_sunny_outlined),
            selectedIcon: Icon(Icons.wb_sunny_rounded),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_border_rounded),
            selectedIcon: Icon(Icons.bookmark_rounded),
            label: 'Plans',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights_rounded),
            label: 'Progress',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
