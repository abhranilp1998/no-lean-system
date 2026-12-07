import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/page_layout.dart';
import '../../planning/application/workspace_controller.dart';
import '../../restrictions/presentation/permission_panel.dart';
import '../application/context_controller.dart';
import '../domain/context_rules.dart';

class ScheduleEditor extends ConsumerStatefulWidget {
  const ScheduleEditor({super.key, this.rule});
  final ScheduleRule? rule;
  @override
  ConsumerState<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends ConsumerState<ScheduleEditor> {
  final _name = TextEditingController();
  final _days = <int>{1, 2, 3, 4, 5};
  String? _goal;
  int _start = 9 * 60, _end = 10 * 60;
  bool _enabled = false, _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    _goal =
        rule?.goalId ?? ref.read(workspaceProvider).workspace.goals.first.id;
    if (rule != null) {
      _name.text = rule.name;
      _days
        ..clear()
        ..addAll(rule.weekdays);
      _start = rule.startMinute;
      _end = rule.endMinute;
      _enabled = rule.enabled;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _time(bool start) async {
    final minute = start ? _start : _end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    if (picked != null && mounted) {
      setState(() {
        if (start) {
          _start = picked.hour * 60 + picked.minute;
        } else {
          _end = picked.hour * 60 + picked.minute;
        }
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final state = ref.read(workspaceProvider).workspace;
      final goal = state.goals.firstWhere((goal) => goal.id == _goal);
      final profile = state.profiles.firstWhere(
        (profile) => profile.id == goal.profileId,
      );
      final controller = ref.read(contextRulesProvider);
      await controller.saveSchedule(
        ScheduleRule(
          id: widget.rule?.id ?? controller.newId(),
          name: _name.text.trim(),
          goalId: goal.id,
          weekdays: _days,
          startMinute: _start,
          endMinute: _end,
          enabled: _enabled,
          apps: profile.apps,
          skippedDate: widget.rule?.skippedDate,
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error is StateError ? error.message.toString() : 'Enter a name, select at least one day and choose different start/end times. Saving must succeed before rules change.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspaceProvider).workspace;
    final goal = state.goals.firstWhere((goal) => goal.id == _goal);
    final profile = state.profiles.firstWhere(
      (profile) => profile.id == goal.profileId,
    );
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Recurring schedule')),
        body: SafeArea(
          child: PageLayout(
            children: [
              TextField(
                controller: _name,
                enabled: !_saving,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Schedule name'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _goal,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Intention'),
                items: [
                  for (final goal in state.goals)
                    DropdownMenuItem(
                      value: goal.id,
                      child: Text(goal.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _goal = value),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (var day = 1; day <= 7; day++)
                    FilterChip(
                      label: Text(
                        ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day -
                            1],
                      ),
                      selected: _days.contains(day),
                      onSelected: _saving
                          ? null
                          : (value) => setState(() {
                              if (value) {
                                _days.add(day);
                              } else {
                                _days.remove(day);
                              }
                            }),
                    ),
                ],
              ),
              TextButton(
                onPressed: _saving ? null : () => _time(true),
                child: Text('Start · ${clockLabel(_start)}'),
              ),
              TextButton(
                onPressed: _saving ? null : () => _time(false),
                child: Text('End · ${clockLabel(_end)}'),
              ),
              Text(
                '${profile.apps.length} apps from this intention’s profile. Saving snapshots the current selection. Edit the profile in Prepare focus session → Choose apps first if needed.',
              ),
              SwitchListTile(
                title: const Text('Enable schedule'),
                subtitle: const Text(
                  'With selected apps, this arms a visible service even outside the window. It keeps restrictions independent of focus sessions.',
                ),
                value: _enabled,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _enabled = value),
              ),
              if (profile.apps.isNotEmpty)
                const PermissionPanel()
              else
                const Text(
                  'With no selected apps, this is an in-app time suggestion only. It does not start background monitoring.',
                ),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save schedule'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
