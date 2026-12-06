import '../../context/presentation/context_rules_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../application/session_controller.dart';
import '../domain/focus_session.dart';
import 'break_screen.dart';

String sessionTime(int milliseconds) {
  final seconds = (milliseconds / 1000).ceil();
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key, required this.sessionId});
  final String sessionId;
  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  final _note = TextEditingController();
  String _helpfulness = 'unsure';
  String? _error;
  bool _working = false;
  @override
  void initState() {
    super.initState();
    final reflection = ref
        .read(workspaceProvider)
        .workspace
        .sessions
        .firstWhere((session) => session.id == widget.sessionId)
        .reflection;
    _note.text = reflection?.note ?? '';
    _helpfulness = reflection?.helpfulness ?? 'unsure';
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not save the change. Your previous session state is intact. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _end(bool cancel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(cancel ? 'Cancel this session?' : 'Finish this session?'),
        content: Text(
          cancel
              ? 'Your recorded time will remain in history, marked cancelled.'
              : 'Your recorded time will be saved. Armed schedules remain active. You can add a reflection afterward.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(cancel ? 'Cancel session' : 'Finish session'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _perform(() => ref.read(sessionProvider).end(cancel: cancel));
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final controller = ref.watch(sessionProvider);
    final session = workspace.workspace.sessions.firstWhere(
      (session) => session.id == widget.sessionId,
    );
    final clock = controller.now;
    final activeBreaks = clock == null
        ? <AppBreak>[]
        : session.breaks.where((item) => item.activeAt(clock)).toList();
    final disabled = _working || workspace.isSaving;
    return Scaffold(
      appBar: AppBar(title: const Text('Your focus session')),
      body: SafeArea(
        child: PageLayout(
          children: [
            SectionHeading(
              session.title,
              subtitle: session.reason.isEmpty ? null : session.reason,
            ),
            InfoCard(
              title: session.isActive
                  ? '${sessionTime(clock == null ? session.plannedMs - session.accumulatedMs : session.remainingAt(clock))} remaining'
                  : session.endReason == 'timerElapsed'
                  ? 'Time elapsed'
                  : session.state == FocusState.interrupted
                  ? 'Session interrupted'
                  : session.state == FocusState.cancelled
                  ? 'Session cancelled'
                  : 'Session finished',
              body: session.isActive
                  ? '${session.state == FocusState.paused ? "Paused · session restrictions off" : controller.protectionLabel}\n\n${session.apps.isEmpty ? "Timer-only session" : "${session.apps.length} selected apps"}'
                  : '${sessionTime(session.accumulatedMs)} recorded session time. This is not a measure of concentration.${session.state == FocusState.interrupted ? " A device restart interrupted timing; unconfirmed time was not added." : ""}',
              icon: Icons.timelapse_rounded,
            ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
            if (session.isActive) ...[
              if (session.state == FocusState.running)
                FilledButton(
                  onPressed: disabled ? null : () => _perform(controller.pause),
                  child: const Text('Pause session timer'),
                )
              else
                FilledButton(
                  onPressed: disabled
                      ? null
                      : () => _perform(controller.resume),
                  child: const Text('Resume session'),
                ),
              if (session.state == FocusState.running &&
                  session.apps.isNotEmpty &&
                  activeBreaks.isEmpty)
                OutlinedButton(
                  onPressed: disabled
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const BreakScreen(),
                          ),
                        ),
                  child: const Text('Take a temporary app break'),
                ),
              if (activeBreaks.isNotEmpty)
                InfoCard(
                  title: 'One-app break',
                  body:
                      '${session.apps.firstWhere((app) => app.packageName == activeBreaks.first.packageName).label} · ${sessionTime(activeBreaks.first.endElapsedMs - clock!.elapsedMs)} remaining. Other selected apps remain restricted.',
                  action: TextButton(
                    onPressed: disabled
                        ? null
                        : () => _perform(controller.endBreak),
                    child: const Text('End break now'),
                  ),
                ),
              TextButton(
                onPressed: disabled ? null : () => _end(false),
                child: const Text('Finish session'),
              ),
              TextButton(
                onPressed: disabled ? null : () => _end(true),
                child: const Text('Cancel session'),
              ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const ContextRulesScreen(),
                  ),
                ),
                child: const Text('Manage context rules'),
              ),
              TextButton(
                onPressed: disabled ? null : controller.sync,
                child: const Text('Retry protection update'),
              ),
            ] else ...[
              Text(
                session.reflection == null
                    ? 'An optional reflection'
                    : 'Reflection saved · you can update it',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              DropdownButtonFormField<String>(
                initialValue: _helpfulness,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'How did this session feel?',
                ),
                items: [
                  for (final value in [
                    'helpful',
                    'mixed',
                    'unhelpful',
                    'unsure',
                  ])
                    DropdownMenuItem(value: value, child: Text(value)),
                ],
                onChanged: disabled
                    ? null
                    : (value) => setState(() => _helpfulness = value!),
              ),
              TextField(
                controller: _note,
                enabled: !disabled,
                minLines: 2,
                maxLines: 6,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'What did you do or notice? (optional)',
                ),
              ),
              FilledButton(
                onPressed: disabled
                    ? null
                    : () => _perform(
                        () => controller.reflect(
                          session.id,
                          SessionReflection(
                            note: _note.text,
                            helpfulness: _helpfulness,
                          ),
                        ),
                      ),
                child: const Text('Save reflection'),
              ),
              TextButton(
                onPressed: disabled ? null : () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
