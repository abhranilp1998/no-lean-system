import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../sessions/application/session_controller.dart';

class PermissionPanel extends ConsumerWidget {
  const PermissionPanel({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(sessionProvider);
    final device = controller.device;
    return InfoCard(
      title: 'Your choice to restrict apps',
      body:
          'During a session or matching schedule, Intent uses app usage access to detect selected '
          'apps and display-over-other-apps access to show a pause screen. '
          'A notification keeps the service visible, including while schedules await their windows. Intent does '
          'not read app content or use accessibility access. Essential apps '
          'and NO LEAN stay accessible.',
      icon: Icons.shield_outlined,
      action: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in [
            ('usage', 'App usage access', device?.usageAccess == true),
            ('overlay', 'Display over other apps', device?.overlay == true),
            (
              'notifications',
              'Session notifications',
              device?.notifications == true,
            ),
          ])
            TextButton(
              onPressed: item.$3
                  ? null
                  : () async {
                      try {
                        await controller.gateway.requestAccess(item.$1);
                        await controller.refresh();
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not open access settings. Try again on Android.',
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: Text('${item.$2} · ${item.$3 ? "allowed" : "enable"}'),
            ),
          TextButton(
            onPressed: controller.refresh,
            child: const Text('Refresh access status'),
          ),
        ],
      ),
    );
  }
}
