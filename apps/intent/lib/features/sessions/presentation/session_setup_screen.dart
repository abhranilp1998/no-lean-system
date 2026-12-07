import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../../restrictions/presentation/app_picker_screen.dart';
import '../../restrictions/presentation/permission_panel.dart';
import '../application/session_controller.dart';
import 'session_screen.dart';

class SessionSetupScreen extends ConsumerStatefulWidget {
  const SessionSetupScreen({super.key, required this.goalId});
  final String goalId;
  @override
  ConsumerState<SessionSetupScreen> createState() => _SetupState();
}

class _SetupState extends ConsumerState<SessionSetupScreen> {
  bool _starting = false;
  String? _error;
  Future<void> _start() async {
    if (_starting) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final sessions = ref.read(sessionProvider);
      await sessions.start(widget.goalId);
      final sessionId = sessions.active!.id;
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => SessionScreen(sessionId: sessionId),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = error is StateError ? error.message.toString() : 'Could not start. Your previous history is unchanged. Please retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final goal = workspace.workspace.goals.firstWhere(
      (goal) => goal.id == widget.goalId,
    );
    final profile = workspace.workspace.profiles.firstWhere(
      (profile) => profile.id == goal.profileId,
    );
    return PopScope(
      canPop: !_starting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Prepare your session')),
        body: SafeArea(
          child: PageLayout(
            children: [
              SectionHeading(
                goal.title,
                subtitle: goal.reason.isEmpty ? null : goal.reason,
              ),
              InfoCard(
                title: '${profile.durationMinutes} minutes, with intention',
                body: profile.apps.isEmpty
                    ? 'Timer only. No other apps will be restricted.'
                    : '${profile.apps.length} selected apps will be restricted. A temporary break allows one app; the session timer keeps running.',
                action: TextButton(
                  onPressed: _starting
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                AppPickerScreen(profileId: profile.id),
                          ),
                        ),
                  child: const Text('Choose apps'),
                ),
              ),
              if (profile.apps.isNotEmpty) const PermissionPanel(),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              FilledButton(
                onPressed: _starting ? null : _start,
                child: Text(_starting ? 'Starting…' : 'Start session'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
