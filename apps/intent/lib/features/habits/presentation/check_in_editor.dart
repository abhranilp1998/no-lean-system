import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../application/habit_controller.dart';
import '../domain/habit.dart';

class CheckInEditor extends ConsumerStatefulWidget {
  const CheckInEditor({super.key, required this.habitId, required this.date});
  final String habitId, date;
  @override
  ConsumerState<CheckInEditor> createState() => _CheckInEditorState();
}

class _CheckInEditorState extends ConsumerState<CheckInEditor> {
  final _note = TextEditingController();
  CheckInOutcome? _outcome;
  String? _error;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    final old = ref
        .read(workspaceProvider)
        .workspace
        .checkIns
        .where((c) => c.habitId == widget.habitId && c.date == widget.date)
        .firstOrNull;
    _outcome = old?.outcome;
    _note.text = old?.note ?? '';
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save({String? removeId}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final controller = ref.read(habitProvider);
      if (removeId != null) {
        await controller.removeCheckIn(removeId);
      } else {
        await controller.checkIn(
          habitId: widget.habitId,
          date: widget.date,
          outcome: _outcome!,
          note: _note.text,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is StateError ? e.message.toString() : 'Could not save this check-in. Your draft is kept; please retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final state = workspace.workspace;
    final habit = state.habits.firstWhere((h) => h.id == widget.habitId);
    final version = habit.versionOn(widget.date)!;
    final old = state.checkIns
        .where((c) => c.habitId == habit.id && c.date == widget.date)
        .firstOrNull;
    final editable =
        !workspace.demoEnabled &&
        ref.read(habitProvider).canCorrect(widget.date);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Habit check-in')),
        body: SafeArea(
          child: PageLayout(
            children: [
              SectionHeading(
                version.title,
                subtitle: '${widget.date} · plan version ${version.revision}',
              ),
              const Text(
                'What happened? Choose your own record. No outcome is selected automatically.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final outcome in CheckInOutcome.values)
                    ChoiceChip(
                      label: Text(outcomeLabel(outcome)),
                      selected: _outcome == outcome,
                      onSelected: editable && !_saving
                          ? (_) => setState(() => _outcome = outcome)
                          : null,
                    ),
                ],
              ),
              TextField(
                controller: _note,
                enabled: editable && !_saving,
                maxLength: 500,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              if (!editable)
                const Text(
                  'This record is read-only. Corrections are available for today and the previous six days.',
                ),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              FilledButton(
                onPressed: editable && !_saving && _outcome != null
                    ? () => _save()
                    : null,
                child: Text(_saving ? 'Saving…' : 'Save check-in'),
              ),
              if (old != null)
                TextButton(
                  onPressed: editable && !_saving
                      ? () async {
                          final remove = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Remove this check-in?'),
                              content: const Text(
                                'This date returns to not logged. The habit plan stays unchanged.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  child: const Text('Keep check-in'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  child: const Text('Remove check-in'),
                                ),
                              ],
                            ),
                          );
                          if (remove == true) await _save(removeId: old.id);
                        }
                      : null,
                  child: const Text('Remove check-in'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
