import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../recovery/application/recovery_provider.dart';
import '../domain/life_insights.dart';
import '../domain/life_models.dart';
import '../domain/promise_ledger.dart';
import '../domain/reflection_models.dart';
import '../domain/reflection_questions.dart';
import 'reflection_common.dart';

/// Friend notes, shown as "From your friend".
class FriendNoteCards extends StatelessWidget {
  const FriendNoteCards({required this.notes, required this.day, super.key});
  final List<FriendNote> notes;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const SizedBox.shrink();
    // One note per day, rotating.
    final i =
        DateTime.utc(
          day.year,
          day.month,
          day.day,
        ).difference(DateTime.utc(2020)).inDays %
        notes.length;
    final n = notes[i];
    return RfCard(
      title: n.author.isEmpty
          ? 'FROM YOUR FRIEND'
          : 'FROM ${n.author.toUpperCase()}',
      lines: [n.text],
      accent: purple,
    );
  }
}

/// The question form shared by the nightly reflection and the autopsy.
class _QuestionForm extends StatelessWidget {
  const _QuestionForm({
    required this.questions,
    required this.controllers,
    required this.tone,
  });
  final List<ReflectionQuestion> questions;
  final Map<String, TextEditingController> controllers;
  final ReflectionTone tone;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final q in questions) ...[
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            q.text(tone),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        ),
        TextField(
          key: ValueKey('q-${q.id}'),
          controller: controllers[q.id],
          minLines: 2,
          maxLines: 5,
          maxLength: ReflectionAnswer.maxLength,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Write it. Nobody sees this but you.',
            counterText: '',
          ),
        ),
      ],
    ],
  );
}

List<ReflectionAnswer> _answers(
  List<ReflectionQuestion> qs,
  Map<String, TextEditingController> c,
  ReflectionTone tone,
) => [
  for (final q in qs)
    if (c[q.id]!.text.trim().isNotEmpty)
      ReflectionAnswer(
        questionId: q.id,
        question: q.text(tone),
        answer: c[q.id]!.text.trim().substring(
          0,
          c[q.id]!.text.trim().length.clamp(0, ReflectionAnswer.maxLength),
        ),
      ),
];

class NightlyReflectionScreen extends ConsumerStatefulWidget {
  const NightlyReflectionScreen({this.nowOverride, super.key});
  final DateTime? nowOverride;

  static Future<void> open(BuildContext context, {DateTime? now}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => NightlyReflectionScreen(nowOverride: now),
        ),
      );

  @override
  ConsumerState<NightlyReflectionScreen> createState() => _NightlyState();
}

class _NightlyState extends ConsumerState<NightlyReflectionScreen> {
  final _c = <String, TextEditingController>{};
  final _promise = TextEditingController();
  double? _sleep;
  int? _meals;
  bool _saving = false;

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _promise.dispose();
    super.dispose();
  }

  Future<void> _save(List<ReflectionQuestion> qs) async {
    final r = ref.read(recoveryProvider);
    final tone = r.reflectionSettings.tone;
    final answers = _answers(qs, _c, tone);
    final promiseText = _promise.text.trim();
    if (answers.isEmpty &&
        promiseText.isEmpty &&
        _sleep == null &&
        _meals == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tone.say(
              'Blank answers are an answer too. Write at least one.',
              'Answer at least one question.',
            ),
          ),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    await saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) {
          ReflectionPromise? p;
          if (promiseText.isNotEmpty) {
            p = ReflectionPromise.create(
              promiseText,
              at: _now,
              dueBy: promiseDueBy(_now, r.riskWindow),
            );
          }
          final entry = ReflectionEntry.create(
            kind: ReflectionKind.nightly,
            at: _now,
            answers: [
              ...answers,
              if (p != null)
                ReflectionAnswer(
                  questionId: 'promise',
                  question: promiseQuestion.text(tone),
                  answer: p.text,
                ),
            ],
            promiseId: p?.id,
            sleepHours: _sleep,
            meals: _meals,
          );
          return c.copyWith(
            entries: [...c.entries, entry],
            promises: [...c.promises, ?p],
          );
        },
      ),
    );
    if (mounted) {
      setState(() => _saving = false);
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(recoveryProvider);
    final tone = r.reflectionSettings.tone;
    final content = r.reflectionContent;
    final qs = questionsFor(_now);
    for (final q in qs) {
      _c.putIfAbsent(q.id, TextEditingController.new);
    }
    final promises = promisesToCheck(
      applySlipEvidence(content.promises, r.events, _now),
      _now,
    );
    final blocks = blocksToCheck(content.life, _now);
    final autopsy =
        content.entries.where((e) => e.kind == ReflectionKind.autopsy).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final lastLie = autopsy.isEmpty ? null : autopsy.first;
    final done = content.entries.any(
      (e) =>
          e.kind == ReflectionKind.nightly &&
          DateUtils.isSameDay(e.createdAt.toLocal(), _now),
    );
    return RfPage(
      title: tone.say('NIGHTLY RECEIPT', 'NIGHTLY CHECK-IN'),
      bottom: RfButton(
        _saving ? 'SAVING…' : 'SAVE REFLECTION',
        icon: Icons.check,
        color: toxic,
        onPressed: _saving ? null : () => _save(qs),
      ),
      children: [
        Text(
          tone.say(
            'Three questions. Two minutes. No lying — the only person you can fool here is you.',
            'Three questions, two minutes. Be honest with yourself.',
          ),
          style: const TextStyle(color: muted, height: 1.4),
        ),
        if (done)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Already answered tonight. Another entry is fine.',
              style: TextStyle(color: toxic),
            ),
          ),
        const SizedBox(height: 10),
        FriendNoteCards(notes: content.friendNotes, day: _now),
        if (promises.isNotEmpty) ...[
          RfLabel(
            tone.say('YOU PROMISED. DID YOU?', 'YOUR PROMISES'),
            color: magenta,
          ),
          for (final p in promises) _PromiseCheck(promise: p, now: _now),
        ],
        if (blocks.isNotEmpty) ...[
          const RfLabel('YESTERDAY\'S PLAN', color: cyan),
          for (final b in blocks) _BlockCheck(placed: b, now: _now),
        ],
        if (lastLie?.answerTo('the_lie') != null)
          RfCard(
            title:
                'LAST AUTOPSY, ${DateFormat('d MMM').format(lastLie!.createdAt.toLocal())}',
            lines: [
              'The lie was: "${lastLie.answerTo('the_lie')}"',
              if (lastLie.answerTo('tonight') != null)
                'You said you\'d: "${lastLie.answerTo('tonight')}"',
            ],
            accent: red,
          ),
        _QuestionForm(questions: qs, controllers: _c, tone: tone),
        const RfLabel('THE BASICS (OPTIONAL)'),
        const Text(
          'Hours slept last night',
          style: TextStyle(color: Colors.white),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final h in [4.0, 5.0, 6.0, 7.0, 8.0, 9.0])
              ChoiceChip(
                label: Text(
                  h == 4
                      ? '≤4'
                      : h == 9
                      ? '9+'
                      : '${h.toInt()}',
                ),
                selected: _sleep == h,
                onSelected: (s) => setState(() => _sleep = s ? h : null),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text('Meals eaten today', style: TextStyle(color: Colors.white)),
        Wrap(
          spacing: 6,
          children: [
            for (final m in [0, 1, 2, 3])
              ChoiceChip(
                label: Text(m == 3 ? '3+' : '$m'),
                selected: _meals == m,
                onSelected: (s) => setState(() => _meals = s ? m : null),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: Text(
            promiseQuestion.text(tone),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        TextField(
          key: const ValueKey('promise'),
          controller: _promise,
          maxLength: ReflectionPromise.maxLength,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'I won\'t go to … tonight.',
            counterText: '',
          ),
        ),
      ],
    );
  }
}

class _PromiseCheck extends ConsumerWidget {
  const _PromiseCheck({required this.promise, required this.now});
  final ReflectionPromise promise;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.read(recoveryProvider);
    Future<void> mark(PromiseStatus s) => saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) => c.copyWith(
          promises: [
            for (final p in c.promises)
              p.id == promise.id ? p.mark(s, at: now) : p,
          ],
        ),
      ),
    );
    return RfCard(
      title: 'PROMISED ${DateFormat('d MMM').format(promise.madeAt.toLocal())}',
      lines: ['"${promise.text}"'],
      accent: magenta,
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => mark(PromiseStatus.kept),
              child: const Text('KEPT'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: red),
              onPressed: () => mark(PromiseStatus.broken),
              child: const Text('BROKE IT'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlockCheck extends ConsumerWidget {
  const _BlockCheck({required this.placed, required this.now});
  final PlacedBlock placed;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.read(recoveryProvider);
    Future<void> mark(bool done) => saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) => c.copyWith(
          life: c.life.copyWith(
            checks: [
              ...c.life.checks,
              PlanCheck(
                day: dayKeyOf(placed.start),
                blockId: placed.block.id,
                activity: placed.block.activity,
                done: done,
                at: now,
              ),
            ],
          ),
        ),
      ),
    );
    return RfCard(
      title:
          '${DateFormat('EEE d MMM').format(placed.start)} · ${placed.block.timeLabel}',
      lines: [placed.block.activity],
      accent: cyan,
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => mark(true),
              child: const Text('DONE'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: red),
              onPressed: () => mark(false),
              child: const Text('SKIPPED'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Post-slip autopsy. Saved, then resurfaced in nightly reflections and
/// receipts.
class AutopsyScreen extends ConsumerStatefulWidget {
  const AutopsyScreen({
    this.relapseEventId,
    this.nowOverride,
    this.onClose,
    super.key,
  });
  final String? relapseEventId;
  final DateTime? nowOverride;

  /// Set when shown in place (after an unlock) instead of as a route: called
  /// on save and on LATER.
  final VoidCallback? onClose;

  static Future<void> open(BuildContext context, {String? relapseEventId}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AutopsyScreen(relapseEventId: relapseEventId),
        ),
      );

  @override
  ConsumerState<AutopsyScreen> createState() => _AutopsyState();
}

class _AutopsyState extends ConsumerState<AutopsyScreen> {
  final _c = {for (final q in autopsyQuestions) q.id: TextEditingController()};
  final _promise = TextEditingController();

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _promise.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final r = ref.read(recoveryProvider);
    final tone = r.reflectionSettings.tone;
    final answers = _answers(autopsyQuestions, _c, tone);
    if (answers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Write at least one answer.')),
      );
      return;
    }
    final promiseText = _promise.text.trim();
    await saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) {
          final p = promiseText.isEmpty
              ? null
              : ReflectionPromise.create(
                  promiseText,
                  at: _now,
                  dueBy: promiseDueBy(_now, r.riskWindow),
                );
          final e = ReflectionEntry.create(
            kind: ReflectionKind.autopsy,
            at: _now,
            answers: [
              ...answers,
              if (p != null)
                ReflectionAnswer(
                  questionId: 'promise',
                  question: promiseQuestion.text(tone),
                  answer: p.text,
                ),
            ],
            relapseEventId:
                widget.relapseEventId ?? latestUnexaminedSlip(r.events, c)?.id,
            promiseId: p?.id,
          );
          return c.copyWith(
            entries: [...c.entries, e],
            promises: [...c.promises, ?p],
          );
        },
      ),
    );
    if (!mounted) return;
    if (widget.onClose case final close?) {
      close();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(recoveryProvider);
    final tone = r.reflectionSettings.tone;
    return RfPage(
      title: 'SLIP AUTOPSY',
      actions: [
        if (widget.onClose case final close?)
          TextButton(
            key: const ValueKey('autopsy-later'),
            onPressed: close,
            child: const Text('LATER', style: TextStyle(color: muted)),
          ),
      ],
      bottom: RfButton(
        'SAVE AUTOPSY',
        icon: Icons.check,
        color: magenta,
        onPressed: _save,
      ),
      children: [
        Text(
          tone.say(
            'It happened. Now take it apart so it can\'t happen the same way again. Facts, not feelings.',
            'It happened. Look at it honestly so tonight goes differently.',
          ),
          style: const TextStyle(color: muted, height: 1.4),
        ),
        const SizedBox(height: 10),
        FriendNoteCards(notes: r.reflectionContent.friendNotes, day: _now),
        _QuestionForm(questions: autopsyQuestions, controllers: _c, tone: tone),
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            promiseQuestion.text(tone),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        TextField(
          controller: _promise,
          maxLength: ReflectionPromise.maxLength,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(counterText: ''),
        ),
      ],
    );
  }
}
