import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../recovery/application/recovery_provider.dart';
import '../domain/life_models.dart';
import 'reflection_common.dart';

/// Built-in items he can start from. Every one is fully editable.
const planPresets = <(String, int, int)>[
  ('Walk outside, no phone', 17 * 60 + 15, 20),
  ('Jog or brisk walk', 17 * 60 + 30, 30),
  ('Gym', 19 * 60 + 30, 60),
  ('Hobby block', 18 * 60 + 30, 60),
  ('Get off one stop early / walk the last stretch', 19 * 60, 15),
  ('Lunch-break walk', 14 * 60, 10),
  ('20-min home workout', 20 * 60 + 30, 20),
];

/// Edit (or create) one plan block: name, start, length, days, a separate
/// day-off time when work hours are set, and a reminder.
class PlanBlockEditorScreen extends ConsumerStatefulWidget {
  const PlanBlockEditorScreen({
    this.block,
    this.seed,
    this.nowOverride,
    super.key,
  });

  /// Editing an existing block (null: a new one).
  final PlanBlock? block;

  /// Prefill for a new block (a suggestion he tapped).
  final PlanBlock? seed;
  final DateTime? nowOverride;

  static Future<void> open(
    BuildContext context, {
    PlanBlock? block,
    PlanBlock? seed,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PlanBlockEditorScreen(block: block, seed: seed),
    ),
  );

  @override
  ConsumerState<PlanBlockEditorScreen> createState() => _EditorState();
}

class _EditorState extends ConsumerState<PlanBlockEditorScreen> {
  late final PlanBlock? _src = widget.block ?? widget.seed;
  late final _name = TextEditingController(text: _src?.activity ?? '');
  late int _start = _src?.startMinutes ?? 17 * 60 + 30;
  late int _minutes = _src?.durationMinutes ?? 30;
  late Set<int> _days = {...(_src?.days ?? PlanBlock.allDays)};
  late bool _offDay = _src?.hasOffDayTime ?? false;
  late int _offStart = _src?.offDayStartMinutes ?? _start;
  late int _offMinutes =
      _src?.offDayDurationMinutes ?? _src?.durationMinutes ?? 45;
  late bool _remind = _src?.remind ?? false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  int _clampMin(int m) => m.clamp(PlanBlock.minMinutes, PlanBlock.maxMinutes);

  Future<void> _save() async {
    final r = ref.read(recoveryProvider);
    final work = r.reflectionContent.life.work;
    final useOff = work.enabled && _offDay;
    PlanBlock next;
    try {
      final existing = widget.block;
      next = existing == null
          ? PlanBlock.create(
              _name.text,
              startMinutes: _start,
              durationMinutes: _minutes,
              days: _days,
              offDayStartMinutes: useOff ? _offStart : null,
              offDayDurationMinutes: useOff ? _offMinutes : null,
              remind: _remind,
              at: widget.nowOverride,
            )
          : () {
              if (_name.text.trim().isEmpty) {
                throw const FormatException('Name the block.');
              }
              if (_days.isEmpty) {
                throw const FormatException('Pick at least one day.');
              }
              return existing.copyWith(
                activity: _name.text.trim(),
                startMinutes: _start,
                durationMinutes: _minutes,
                days: _days,
                offDayStartMinutes: useOff ? _offStart : null,
                offDayDurationMinutes: useOff ? _offMinutes : null,
                clearOffDay: !useOff,
                remind: _remind,
              );
            }();
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    if (widget.block == null &&
        r.reflectionContent.life.plan.length >= PlanBlock.maxBlocks) {
      setState(() => _error = 'Plan is full (${PlanBlock.maxBlocks} blocks).');
      return;
    }
    await saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) => c.copyWith(
          life: c.life.copyWith(
            plan: widget.block == null
                ? [...c.life.plan, next]
                : [for (final b in c.life.plan) b.id == next.id ? next : b],
          ),
        ),
      ),
      done: 'Plan saved: ${next.activity} ${next.timeLabel}.',
    );
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _delete() async {
    final b = widget.block;
    if (b == null) return;
    final r = ref.read(recoveryProvider);
    await saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) => c.copyWith(
          life: c.life.copyWith(
            plan: [
              for (final x in c.life.plan)
                if (x.id != b.id) x,
            ],
          ),
        ),
      ),
    );
    if (mounted) Navigator.of(context).maybePop();
  }

  Widget _timeRow({
    required String keyPrefix,
    required String label,
    required int start,
    required int minutes,
    required ValueChanged<int> onStart,
    required ValueChanged<int> onMinutes,
  }) => GlassCard(
    accent: cyan,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 12)),
        Row(
          children: [
            IconButton(
              key: ValueKey('$keyPrefix-start-minus'),
              tooltip: '15 min earlier',
              icon: const Icon(Icons.remove, color: cyan),
              onPressed: () => onStart((start - 15) % 1440),
            ),
            TextButton(
              key: ValueKey('$keyPrefix-start'),
              onPressed: () async {
                final m = await pickMinutes(context, start);
                if (m != null) onStart(m);
              },
              child: Text(
                PlanBlock.clock(start),
                style: displayFont(fontSize: 26, color: Colors.white),
              ),
            ),
            IconButton(
              key: ValueKey('$keyPrefix-start-plus'),
              tooltip: '15 min later',
              icon: const Icon(Icons.add, color: cyan),
              onPressed: () => onStart((start + 15) % 1440),
            ),
            const Spacer(),
            Text(
              'to ${PlanBlock.clock(start + minutes)}',
              style: const TextStyle(color: muted),
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              key: ValueKey('$keyPrefix-minutes-minus'),
              tooltip: 'Shorter',
              icon: const Icon(Icons.remove_circle_outline, color: muted),
              onPressed: () => onMinutes(_clampMin(minutes - 5)),
            ),
            Text(
              '$minutes min',
              key: ValueKey('$keyPrefix-minutes'),
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            IconButton(
              key: ValueKey('$keyPrefix-minutes-plus'),
              tooltip: 'Longer',
              icon: const Icon(Icons.add_circle_outline, color: muted),
              onPressed: () => onMinutes(_clampMin(minutes + 5)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                spacing: 4,
                children: [
                  for (final m in const [10, 20, 30, 45, 60])
                    ChoiceChip(
                      label: Text('$m'),
                      selected: minutes == m,
                      onSelected: (_) => onMinutes(m),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(recoveryProvider);
    final work = r.reflectionContent.life.work;
    final editing = widget.block != null;
    return RfPage(
      title: editing ? 'EDIT BLOCK' : 'NEW BLOCK',
      actions: [
        if (editing)
          IconButton(
            key: const ValueKey('block-delete'),
            tooltip: 'Delete block',
            icon: const Icon(Icons.delete_outline, color: muted),
            onPressed: _delete,
          ),
      ],
      bottom: RfButton(
        'SAVE BLOCK',
        key: const ValueKey('block-save'),
        icon: Icons.check,
        color: toxic,
        onPressed: _save,
      ),
      children: [
        const Text(
          'Set it to a time you will actually keep. Tomorrow it gets checked.',
          style: TextStyle(color: muted, height: 1.4),
        ),
        const RfLabel('WHAT'),
        TextField(
          key: const ValueKey('block-activity'),
          controller: _name,
          maxLength: 60,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Your own item, e.g. "Football at the park"',
            counterText: '',
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < planPresets.length; i++)
              ActionChip(
                key: ValueKey('preset-$i'),
                label: Text(planPresets[i].$1),
                labelStyle: const TextStyle(fontSize: 11.5),
                onPressed: () => setState(() {
                  _name.text = planPresets[i].$1;
                  _start = planPresets[i].$2;
                  _minutes = planPresets[i].$3;
                }),
              ),
          ],
        ),
        RfLabel(work.enabled ? 'WHEN · WORKDAYS' : 'WHEN', color: cyan),
        _timeRow(
          keyPrefix: 'block',
          label: work.enabled
              ? 'Work ${work.label}. Pick a time outside it.'
              : 'Start time and length.',
          start: _start,
          minutes: _minutes,
          onStart: (v) => setState(() => _start = v),
          onMinutes: (v) => setState(() => _minutes = v),
        ),
        const RfLabel('DAYS'),
        Wrap(
          spacing: 6,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                key: ValueKey('block-day-$d'),
                label: Text(weekdayShort[d - 1]),
                selected: _days.contains(d),
                onSelected: (on) => setState(() {
                  _days = {..._days};
                  on ? _days.add(d) : _days.remove(d);
                }),
              ),
          ],
        ),
        if (work.enabled) ...[
          SwitchListTile(
            key: const ValueKey('block-offday-switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Different time on days off',
              style: TextStyle(color: Colors.white),
            ),
            subtitle: const Text(
              'Off days have room for a bigger block.',
              style: TextStyle(color: muted),
            ),
            value: _offDay,
            onChanged: (v) => setState(() => _offDay = v),
          ),
          if (_offDay)
            _timeRow(
              keyPrefix: 'block-off',
              label: 'Days off',
              start: _offStart,
              minutes: _offMinutes,
              onStart: (v) => setState(() => _offStart = v),
              onMinutes: (v) => setState(() => _offMinutes = v),
            ),
        ],
        SwitchListTile(
          key: const ValueKey('block-remind'),
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Remind me at the start',
            style: TextStyle(color: Colors.white),
          ),
          subtitle: const Text(
            'Uses your private wording setting.',
            style: TextStyle(color: muted),
          ),
          value: _remind,
          onChanged: (v) => setState(() => _remind = v),
        ),
        if (_error != null)
          Text(
            _error!,
            key: const ValueKey('block-error'),
            style: const TextStyle(color: red),
          ),
      ],
    );
  }
}
