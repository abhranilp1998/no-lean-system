import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/intent_theme.dart';
import '../core/widgets/page_layout.dart';
import '../features/planning/application/workspace_controller.dart';
import 'intent_shell.dart';
import '../features/sessions/application/session_host.dart';

class IntentApp extends ConsumerWidget {
  const IntentApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(workspaceProvider);
    return MaterialApp(
      title: 'Intent',
      debugShowCheckedModeBanner: false,
      theme: buildIntentTheme(),
      home: switch (controller.status) {
        WorkspaceStatus.ready => const SessionHost(child: IntentShell()),
        WorkspaceStatus.loading => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        _ => Scaffold(
          appBar: AppBar(title: const Text('Intent')),
          body: SafeArea(
            child: PageLayout(
              children: [
                InfoCard(
                  title: controller.status == WorkspaceStatus.incompatible
                      ? 'A different workspace version'
                      : 'Your workspace could not be opened',
                  body: controller.status == WorkspaceStatus.incompatible
                      ? 'Use an Intent version that supports this workspace. '
                            'Your saved file has been left unchanged.'
                      : 'Your saved file has been left unchanged. Check device '
                            'storage and try again. No empty workspace will '
                            'replace your plans.',
                  action: FilledButton(
                    onPressed: controller.load,
                    child: const Text('Try again'),
                  ),
                ),
              ],
            ),
          ),
        ),
      },
    );
  }
}
