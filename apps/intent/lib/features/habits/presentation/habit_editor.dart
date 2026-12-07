import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../application/habit_controller.dart';
import '../domain/habit.dart';

class HabitEditor extends ConsumerStatefulWidget {
  const HabitEditor({super.key, this.habit});
  final HabitPlan? habit;
  @override
  ConsumerState<HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends ConsumerState<HabitEditor> {
  final _title = TextEditingController();
  final _days = <int>{1, 2, 3, 4, 5, 6, 7};
  String? _goal, _error;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    final version = widget.habit?.versions.last;
    if (version != null) {
      _title.text = version.title;
      _days
        ..clear()
        ..addAll(version.weekdays);
      _goal = version.goalId;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(habitProvider)
          .savePlan(
            id: widget.habit?.id,
            title: _title.text,
            weekdays: _days,
            goalId: _goal,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is StateError ? e.message.toString() : 'Enter a name and at least one day. If saving fails, your draft stays here for retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.habit == null ? 'New habit' : 'Edit habit'),
        ),
        body: SafeArea(
          child: PageLayout(
            children: [
              TextField(
                controller: _title,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Habit name',
                  hintText: 'Read ten pages',
                ),
              ),
              const Text('Choose the days you plan to check in.'),
              Wrap(
                spacing: 8,
                children: [
                  for (var day = 1; day <= 7; day++)
                    FilterChip(
                      label: Text(weekdayNames[day - 1]),
                      selected: _days.contains(day),
                      onSelected: _saving
                          ? null
                          : (selected) => setState(() {
                              if (selected) {
                                _days.add(day);
                              } else {
                                _days.remove(day);
                              }
                            }),
                    ),
                ],
              ),
              DropdownButtonFormField<String>(
                initialValue: _goal ?? '',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Linked intention (optional)',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('No linked intention'),
                  ),
                  for (final goal in workspace.workspace.goals)
                    DropdownMenuItem(
                      value: goal.id,
                      child: Text(goal.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) =>
                          setState(() => _goal = value == '' ? null : value),
              ),
              Text(
                widget.habit == null
                    ? 'Starts today. A check-in is self-reported; a focus session never completes a habit automatically.'
                    : 'Changes start tomorrow. Previous dates and check-ins keep their original plan. Editing again replaces tomorrow’s expected plan with the latest version.',
              ),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save habit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
