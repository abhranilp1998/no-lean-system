import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/action_tile.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/presentation/relapse_auth_dialog.dart';
import '../application/reflection_facts.dart';
import '../domain/promise_ledger.dart';
import '../domain/reflection_models.dart';
import 'fix_your_life_screen.dart';
import 'nightly_reflection_screen.dart';
import 'receipts_screen.dart';
import 'reflection_calendar_screen.dart';
import 'reflection_common.dart';
import 'work_alerts_milestones.dart';

/// Entry point: the verdict, then everything else one tap away.
class ReflectionHubScreen extends ConsumerStatefulWidget {
  const ReflectionHubScreen({this.nowOverride, super.key});
  final DateTime? nowOverride;

  /// Opens behind the PIN/biometric check when a PIN is set.
  static Future<void> open(BuildContext context, WidgetRef ref) async {
    if (!await authorizeReflectionAccess(context, ref) || !context.mounted) {
      return;
    }
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ReflectionHubScreen()));
  }

  @override
  ConsumerState<ReflectionHubScreen> createState() => _HubState();
}

class _HubState extends ConsumerState<ReflectionHubScreen> {
  DateTime get _now => widget.nowOverride ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final r = ref.read(recoveryProvider);
      // Slip logs inside a promise period are facts: mark those broken.
      final applied = applySlipEvidence(
        r.reflectionContent.promises,
        r.events,
        _now,
      );
      if (applied.any(
        (p) => !r.reflectionContent.promises.any(
          (q) => q.id == p.id && q.status == p.status,
        ),
      )) {
        try {
          await r.updateReflection(
            content: (c) => c.copyWith(
              promises: applySlipEvidence(c.promises, r.events, _now),
            ),
          );
        } catch (_) {}
      }
      if (mounted) await celebrateCustomMilestones(context, r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(recoveryProvider);
    final receipts = receiptsFor(r, _now);
    final content = r.reflectionContent;
    final tone = r.reflectionSettings.tone;
    final owed = latestUnexaminedSlip(r.events, content, now: _now);
    final doneTonight = content.entries.any(
      (e) =>
          e.kind == ReflectionKind.nightly &&
          DateUtils.isSameDay(e.createdAt.toLocal(), _now),
    );
    final pending = r.reflection.pending.length;
    Widget gap() => const SizedBox(height: 10);
    return RfPage(
      title: tone.say('FACE IT', 'REFLECT'),
      actions: [
        IconButton(
          tooltip: 'Reflection settings',
          icon: const Icon(Icons.tune),
          onPressed: () => ReflectionSettingsScreen.open(context),
        ),
      ],
      children: [
        Text(
          receipts.headline,
          style: displayFont(
            fontSize: 24,
            color: verdictColor(receipts.verdict),
          ),
        ),
        const SizedBox(height: 6),
        for (final l in receipts.verdictLines)
          Text(l, style: const TextStyle(color: Colors.white, height: 1.4)),
        if (receipts.suspicion.signals.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              receipts.suspicion.signals.first.line,
              style: const TextStyle(color: magenta, height: 1.4),
            ),
          ),
        if (pending > 0) ...[
          gap(),
          RfCard(
            title: 'SEALED REFLECTIONS FROM A BACKUP',
            accent: magenta,
            lines: [
              '$pending sealed ${pending == 1 ? 'copy' : 'copies'} came from another phone. Enter the PIN that phone used to open ${pending == 1 ? 'it' : 'them'}. Until then they are kept untouched.',
            ],
            footer: TextButton(
              onPressed: () async {
                final pin = await showRelapsePinDialog(
                  context,
                  actionLabel: 'OPEN SEALED REFLECTIONS',
                );
                if (pin == null) return;
                final n = await r.unlockImportedReflections(pin);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        n == 0 ? 'That PIN did not open them.' : 'Opened $n.',
                      ),
                    ),
                  );
                }
              },
              child: const Text('ENTER PIN'),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (owed != null) ...[
          ActionTile(
            icon: Icons.search,
            title: 'AUTOPSY OWED',
            subtitle: 'Your last slip has no autopsy. Take it apart.',
            color: red,
            onTap: () => AutopsyScreen.open(context, relapseEventId: owed.id),
          ),
          gap(),
        ],
        ActionTile(
          icon: Icons.nightlight_round,
          title: doneTonight
              ? 'REFLECTION DONE TONIGHT'
              : 'TONIGHT\'S 3 QUESTIONS',
          subtitle: doneTonight
              ? 'Answer again if something changed'
              : 'Two minutes. No lying.',
          color: magenta,
          onTap: () =>
              NightlyReflectionScreen.open(context, now: widget.nowOverride),
        ),
        gap(),
        ActionTile(
          icon: Icons.receipt_long,
          title: 'RECEIPTS',
          subtitle: 'Your numbers, your words, no spin',
          color: cyan,
          onTap: () => ReceiptsScreen.open(context, now: widget.nowOverride),
        ),
        gap(),
        ActionTile(
          icon: Icons.directions_run,
          title: 'FIX YOUR LIFE',
          subtitle: 'Fill the window: plan, move, hobby, goals',
          color: toxic,
          onTap: () => FixYourLifeScreen.open(context, now: widget.nowOverride),
        ),
        gap(),
        ActionTile(
          icon: Icons.calendar_month,
          title: 'CALENDAR',
          subtitle: 'Clean, slip and silent days at a glance',
          color: purple,
          onTap: () =>
              ReflectionCalendarScreen.open(context, now: widget.nowOverride),
        ),
        gap(),
        ActionTile(
          icon: Icons.ios_share,
          title: 'SHARE MY WEEK',
          subtitle: 'You choose who sees it. Nothing is sent on its own.',
          color: muted,
          onTap: () => shareWeek(context, r, _now),
        ),
      ],
    );
  }
}

/// Tone, reminder time, own-words push, and notes from a friend.
class ReflectionSettingsScreen extends ConsumerWidget {
  const ReflectionSettingsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const ReflectionSettingsScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recoveryProvider);
    final s = r.reflectionSettings;
    final notes = r.reflectionContent.friendNotes;
    Future<void> set(ReflectionSettings next) =>
        saveOrWarn(context, () => r.updateReflection(settings: (_) => next));
    return RfPage(
      title: 'REFLECTION SETTINGS',
      children: [
        const RfLabel('TONE'),
        SegmentedButton<ReflectionTone>(
          segments: [
            for (final t in ReflectionTone.values)
              ButtonSegment(value: t, label: Text(t.label)),
          ],
          selected: {s.tone},
          onSelectionChanged: (v) => set(s.copyWith(tone: v.first)),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Brutal goes after the drug and the excuses, never after you. Firm says the same, quieter.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ),
        const RfLabel('NIGHTLY REMINDER'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: s.reminderEnabled,
          onChanged: (v) => set(
            s.copyWith(
              reminderEnabled: v,
              enabledAt: v ? DateTime.now() : null,
            ),
          ),
          title: Text(
            'Remind me at ${hm(s.reminderMinutes)}',
            style: const TextStyle(color: Colors.white),
          ),
          subtitle: Text(
            'Before your ${r.riskWindow.label} window.${r.notificationPrefs.hideSensitive ? ' Posted with private wording.' : ''}',
            style: const TextStyle(color: muted),
          ),
        ),
        TextButton(
          onPressed: () async {
            final m = await pickMinutes(context, s.reminderMinutes);
            if (m != null) await set(s.copyWith(reminderMinutes: m));
          },
          child: const Text('CHANGE TIME'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: s.ownWordsPush,
          onChanged: (v) => set(s.copyWith(ownWordsPush: v)),
          title: const Text(
            'Use my own words in alerts and the widget',
            style: TextStyle(color: Colors.white),
          ),
          subtitle: const Text(
            'Your sharpest past line goes into the risk-window alert and the home widget. Private notification wording and widget privacy always win.',
            style: TextStyle(color: muted),
          ),
        ),
        const RfLabel('FROM YOUR FRIEND', color: purple),
        const Text(
          'Notes written for you by someone who cares — shown in your reflections. Stored only on this phone and in your backups.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        for (final n in notes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(n.text, style: const TextStyle(color: Colors.white)),
            subtitle: n.author.isEmpty
                ? null
                : Text('— ${n.author}', style: const TextStyle(color: muted)),
            onTap: () => _editNote(context, ref, n),
            trailing: IconButton(
              tooltip: 'Delete note',
              icon: const Icon(Icons.delete_outline, color: red),
              onPressed: () => saveOrWarn(
                context,
                () => r.updateReflection(
                  content: (c) => c.copyWith(
                    friendNotes: [
                      for (final x in c.friendNotes)
                        if (x.id != n.id) x,
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (notes.length < FriendNote.maxNotes)
          TextButton.icon(
            onPressed: () => _editNote(context, ref, null),
            icon: const Icon(Icons.add),
            label: const Text('ADD A NOTE FROM A FRIEND'),
          ),
      ],
    );
  }

  Future<void> _editNote(
    BuildContext context,
    WidgetRef ref,
    FriendNote? existing,
  ) async {
    final r = ref.read(recoveryProvider);
    final text = TextEditingController(text: existing?.text);
    final author = TextEditingController(text: existing?.author);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: panel,
        title: Text(existing == null ? 'Note from a friend' : 'Edit note'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: text,
              maxLines: 4,
              maxLength: FriendNote.maxLength,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
            TextField(
              controller: author,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'From (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) => c.copyWith(
          friendNotes: existing == null
              ? [
                  ...c.friendNotes,
                  FriendNote.create(
                    text.text,
                    author: author.text,
                    at: DateTime.now(),
                  ),
                ]
              : [
                  for (final x in c.friendNotes)
                    x.id == existing.id
                        ? x.edit(
                            text.text,
                            author: author.text,
                            at: DateTime.now(),
                          )
                        : x,
                ],
        ),
      ),
    );
  }
}
