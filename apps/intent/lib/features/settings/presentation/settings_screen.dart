import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(workspaceProvider);
    return PageLayout(
      children: [
        const SectionHeading(
          'A space of your own.',
          subtitle: 'Simple choices. Clear boundaries.',
        ),
        Card(
          child: SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.all(20),
            title: const Text('Demo preview'),
            subtitle: const Text(
              'Explore sample plans and progress. Your own '
              'plans stay unchanged. Preview ends when the app restarts.',
            ),
            value: controller.demoEnabled,
            onChanged: controller.isSaving ? null : controller.setDemo,
          ),
        ),
        const InfoCard(
          title: 'Local by default',
          body:
              'Your intentions are stored in this app’s private device '
              'storage. Intent has no account, cloud sync, or analytics. '
              'This version does not provide backup or restore yet.',
          icon: Icons.lock_outline_rounded,
        ),
        const InfoCard(
          title: 'No monitoring is active',
          body:
              'Intent does not monitor app usage, location, or notifications '
              'in this version. Future features will ask for access when '
              'you choose to enable them.',
          icon: Icons.shield_outlined,
        ),
        const InfoCard(
          title: 'Intent · Early preview',
          body:
              'Phase 1: plans, navigation, and sample workspace. '
              'A calmer place to prepare for what matters.',
          icon: Icons.spa_outlined,
        ),
      ],
    );
  }
}
