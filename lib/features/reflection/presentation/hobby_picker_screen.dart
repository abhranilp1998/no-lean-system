import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../recovery/application/recovery_provider.dart';
import '../domain/hobbies.dart';
import '../domain/life_models.dart';
import 'reflection_common.dart';

/// Short quiz → 3 hobbies from the offline list → a 7-day try-it challenge.
class HobbyPickerScreen extends ConsumerStatefulWidget {
  const HobbyPickerScreen({this.nowOverride, this.initial, super.key});
  final DateTime? nowOverride;
  final HobbyQuiz? initial;

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const HobbyPickerScreen()));

  @override
  ConsumerState<HobbyPickerScreen> createState() => _HobbyState();
}

class _HobbyState extends ConsumerState<HobbyPickerScreen> {
  late bool? _social = widget.initial?.social;
  late bool? _active = widget.initial?.active;
  late bool? _outdoor = widget.initial?.outdoor;
  late HobbyBudget? _budget = widget.initial?.budget;
  late bool _evening = widget.initial?.eveningOnly ?? true;

  Widget _q(
    String label,
    List<(String, bool)> options,
    bool? value,
    void Function(bool?) set,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final o in options)
            ChoiceChip(
              label: Text(o.$1),
              selected: value == o.$2,
              onSelected: (s) => setState(() => set(s ? o.$2 : null)),
            ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(recoveryProvider);
    final now = widget.nowOverride ?? DateTime.now();
    final tried = {
      for (final c in r.reflectionContent.life.challenges) c.hobbyId,
    };
    final picks = suggestHobbies(
      HobbyQuiz(
        social: _social,
        active: _active,
        outdoor: _outdoor,
        budget: _budget,
        eveningOnly: _evening,
      ),
    );
    return RfPage(
      title: 'PICK A HOBBY',
      children: [
        const Text(
          'Something has to own your evenings. Make it something you\'d be proud to explain.',
          style: TextStyle(color: muted, height: 1.4),
        ),
        _q(
          'Alone or with people?',
          [('Solo', false), ('Social', true)],
          _social,
          (v) => _social = v,
        ),
        _q(
          'Burn energy or calm down?',
          [('Active', true), ('Calm', false)],
          _active,
          (v) => _active = v,
        ),
        _q(
          'Inside or outside?',
          [('Indoor', false), ('Outdoor', true)],
          _outdoor,
          (v) => _outdoor = v,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: const Text(
            'Budget',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final b in HobbyBudget.values)
              ChoiceChip(
                label: Text(switch (b) {
                  HobbyBudget.free => 'Free',
                  HobbyBudget.low => 'Under ₹1,500/mo',
                  HobbyBudget.medium => 'Can spend more',
                }),
                selected: _budget == b,
                onSelected: (s) => setState(() => _budget = s ? b : null),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _evening,
          onChanged: (v) => setState(() => _evening = v),
          title: const Text(
            'Must work in the evening',
            style: TextStyle(color: Colors.white),
          ),
        ),
        const RfLabel('YOUR 3 PICKS', color: purple),
        for (final h in picks)
          RfCard(
            title: h.name.toUpperCase(),
            accent: purple,
            lines: [h.why, 'Where: ${h.where}', 'Day 1: ${h.steps.first}'],
            footer: RfButton(
              tried.contains(h.id) ? 'TRY AGAIN FOR 7 DAYS' : 'START 7-DAY TRY',
              color: purple,
              icon: Icons.play_arrow,
              onPressed: () async {
                await saveOrWarn(
                  context,
                  () => r.updateReflection(
                    content: (c) => c.copyWith(
                      life: c.life.copyWith(
                        challenges: [
                          for (final x in c.life.challenges)
                            x.isActive(now) ? x.end(now) : x,
                          HobbyChallenge.start(h.id, at: now),
                        ],
                      ),
                    ),
                  ),
                  done: '${h.name}: day 1 starts now.',
                );
                if (context.mounted) Navigator.of(context).maybePop();
              },
            ),
          ),
      ],
    );
  }
}
