import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/layout/tab_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_notice.dart';
import '../../../core/services/save_action.dart';
import '../../reality_check/domain/reality_stats.dart';
import '../../reality_check/domain/recovery_receipts.dart';
import '../../dashboard/presentation/dashboard_dialogs.dart';
import '../../../core/widgets/glass_card.dart';
import '../../cravings/presentation/craving_dialog.dart';
import '../../emergency/presentation/emergency_screen.dart';
import '../../emergency/presentation/hold_to_text_sos.dart';
import '../../recovery/presentation/relapse_log_sheet.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../../recovery/domain/use_check.dart';
import '../../settings/services/trusted_contact_service.dart';
import '../data/feedback_store.dart';
import '../domain/tell_classifier.dart';
import '../domain/tell_assessment.dart';

/// The same short route is available on both versions of the Home screen.
class TellEntryButton extends StatelessWidget {
  const TellEntryButton({super.key});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const ValueKey('tell-open'),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Tell me anything')),
          body: const SafeArea(
            top: false,
            child: TabListView(children: [TellMeAnythingCard(autofocus: true)]),
          ),
        ),
      ),
    ),
    icon: const Icon(Icons.chat_bubble_outline),
    label: const Text('TELL ME ANYTHING'),
  );
}

/// P1 "Tell me anything": free text, classified on the phone, answered with
/// the one action that fits. Nothing is sent anywhere.
class TellMeAnythingCard extends ConsumerStatefulWidget {
  const TellMeAnythingCard({super.key, this.autofocus = false});

  final bool autofocus;

  @override
  ConsumerState<TellMeAnythingCard> createState() => _TellState();
}

class _TellState extends ConsumerState<TellMeAnythingCard> {
  final _text = TextEditingController();
  TellResult? _result;
  String _said = '';
  bool _noteSaved = false;
  bool _queuingUseCheck = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final said = _text.text.trim();
    if (said.isEmpty) return;
    final result = classifyTell(said);
    FocusScope.of(context).unfocus();
    if (result.kind == TellKind.feedback) {
      await ref.read(feedbackStoreProvider).add(said);
    } else if (result.kind == TellKind.aboutToUse) {
      final recovery = ref.read(recoveryProvider);
      if (!_queuingUseCheck && recovery.pendingUseCheck == null) {
        _queuingUseCheck = true;
        unawaited(
          recovery.queueUseCheck(UseCheckTrigger.aboutToUse).whenComplete(() {
            _queuingUseCheck = false;
          }),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _said = said;
      _noteSaved = false;
      _result = result;
      _text.clear();
    });
  }

  Widget _action(String key, String label, IconData icon, VoidCallback onTap) =>
      OutlinedButton.icon(
        key: ValueKey(key),
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
      );

  void _openSos() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const EmergencyScreen(),
        fullscreenDialog: true,
      ),
    );
  }

  Widget _sosAction() => HoldToTextSos(
    onTap: _openSos,
    child: _action('tell-open-sos', 'OPEN SOS', Icons.sos, _openSos),
  );

  Future<void> _callForHelp() async {
    var phone = '';
    try {
      final contact = await ref
          .read(trustedContactServiceProvider)
          .getContact();
      phone = contact?.phone ?? '';
    } catch (_) {
      // The dialer is still useful when contact storage is unavailable.
    }
    try {
      if (await launchUrl(
        Uri(scheme: 'tel', path: phone),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Fall back to the instructions already on screen.
    }
    if (mounted) {
      AppNotice.show(
        context,
        'Open your phone app and call someone you trust.',
        type: AppNoticeType.error,
      );
    }
  }

  Widget _callAction() => FilledButton.icon(
    key: const ValueKey('tell-call-help'),
    onPressed: _callForHelp,
    icon: const Icon(Icons.phone),
    label: const Text('CALL FOR HELP'),
  );

  Widget _logUse(TellResult result, {bool fromReport = true}) => _action(
    'tell-log-relapse',
    'REVIEW USE LOG',
    Icons.history,
    () => showRelapseLogSheet(
      context,
      source: 'tell',
      initialOccurredAt: switch (result.hoursAgo) {
        final int hours => relapseHoursAgo(hours),
        null => null,
      },
      initialType: result.useType ?? RelapseType.other,
      initialNote: fromReport ? _said : null,
    ),
  );

  Widget _logCraving(TellResult result) => _action(
    'tell-log-craving',
    'RATE CRAVING',
    Icons.waves,
    () => showCravingDialog(context, ref, initialIntensity: result.intensity),
  );

  Future<void> _saveMyNote() async {
    if (_noteSaved) return;
    final saved = await saveAction(
      context,
      () => ref.read(recoveryProvider).addFutureLetter(_said),
    );
    if (!saved || !mounted) return;
    setState(() => _noteSaved = true);
    AppNotice.show(context, 'Saved to your notes.');
  }

  List<Widget> _reply(TellResult r) => switch (r.kind) {
    TellKind.urgent => [_callAction()],
    TellKind.mixedUse => [
      _callAction(),
      _logUse(r, fromReport: r.useType != null),
    ],
    TellKind.relapse => [_sosAction(), _logUse(r)],
    TellKind.aboutToUse => [_sosAction(), _logCraving(r)],
    TellKind.feedback => [
      const Text(
        'Saved for AP (the developer). It stays on this phone until you export it.',
      ),
      _action(
        'tell-export-feedback',
        'SEND NOTES TO AP',
        Icons.ios_share,
        () => exportFeedbackToAp(
          ref.read(feedbackStoreProvider),
          share: ref.read(feedbackSharerProvider),
        ),
      ),
    ],
    TellKind.condition || TellKind.other => [
      if (r.kind == TellKind.other)
        Wrap(
          spacing: 8,
          children: [_logCraving(r), _logUse(r, fromReport: false)],
        ),
      _action(
        'tell-check-in',
        'CHECK IN',
        Icons.fact_check_outlined,
        () => showCheckInDialog(context, ref, onHelp: _openSos),
      ),
      if (!_noteSaved && ref.read(recoveryProvider).isLoaded)
        TextButton(
          key: const ValueKey('tell-save-note'),
          onPressed: _saveMyNote,
          child: const Text('SAVE TO MY NOTES'),
        ),
      if (r.kind == TellKind.other)
        _action(
          'tell-save-feedback',
          'KEEP FOR AP',
          Icons.feedback_outlined,
          () async {
            await ref.read(feedbackStoreProvider).add(_said);
            if (mounted) {
              setState(() => _result = const TellResult(TellKind.feedback));
            }
          },
        ),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final recovery = ref.watch(recoveryProvider);
    final contextual = r != null && r.kind != TellKind.feedback;
    final now = recovery.currentTime.toLocal();
    final hours =
        contextual &&
            recovery.realityCheck.receipts &&
            (r.kind == TellKind.aboutToUse ||
                r.kind == TellKind.condition ||
                r.kind == TellKind.other)
        ? DangerHours.fromUses(
            recovery.events.where(isLeanUse).map((e) => e.timestamp).toList(),
            now,
          )
        : null;
    return GlassCard(
      accent: cyan,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('tell-input'),
            controller: _text,
            minLines: 1,
            maxLines: 4,
            autofocus: widget.autofocus,
            scrollPadding: KeyboardSafeScroll.fieldScrollPadding,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              hintText: 'What happened, what you feel, or what to fix…',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const ValueKey('tell-submit'),
            onPressed: _submit,
            child: const Text('TELL'),
          ),
          if (r != null) ...[
            const SizedBox(height: 10),
            if (contextual) ...[
              Text('YOUR NEXT MOVE', style: eyebrowStyle.copyWith(color: cyan)),
              const SizedBox(height: 6),
              Semantics(
                liveRegion: true,
                child: Text(
                  assessTell(
                    result: r,
                    hours: hours,
                    worked: recovery.whatWorked,
                    now: now,
                    highCravings: r.strongUrge
                        ? recovery.highCravingReceipt
                        : null,
                  ),
                  key: const ValueKey('tell-assessment'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            for (final w in _reply(r))
              Padding(padding: const EdgeInsets.only(bottom: 6), child: w),
          ],
        ],
      ),
    );
  }
}
