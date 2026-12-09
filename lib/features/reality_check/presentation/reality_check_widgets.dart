import '../../../core/layout/tab_layout.dart';
import '../../emergency/presentation/emergency_screen.dart';
import '../domain/recovery_receipts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../domain/friend_lines.dart';
import '../domain/reality_facts.dart';
import '../domain/reality_stats.dart';
import '../domain/receipts.dart';
import 'reality_check_screen.dart';

Color realityColor(RealityCategory c) => switch (c) {
  RealityCategory.danger || RealityCategory.law => red,
  RealityCategory.money || RealityCategory.time => toxic,
  RealityCategory.sex || RealityCategory.body => magenta,
  RealityCategory.brain || RealityCategory.people => purple,
  RealityCategory.comeback => cyan,
};

/// One fact: category, his version of the text, and its sources.
class RealityFactTile extends StatelessWidget {
  const RealityFactTile({
    required this.fact,
    required this.stats,
    this.large = false,
    this.plain = false,
    super.key,
  });

  final RealityFact fact;
  final RealityStats stats;
  final bool large;

  /// Show the sourced fact as written, never filled with his own numbers
  /// (used after a benzo-only / alcohol-only log, where "you logged lean and
  /// ..." would be false).
  final bool plain;

  @override
  Widget build(BuildContext context) {
    final color = realityColor(fact.category);
    final personal = !plain && isPersonal(fact, stats);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              fact.category.label,
              style: microStyle.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (personal) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: color),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'YOUR DATA',
                  style: microStyle.copyWith(color: color, fontSize: 8.5),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Text(
          plain ? fact.text : renderFact(fact, stats),
          key: ValueKey('reality-text-${fact.id}'),
          style: TextStyle(
            fontSize: large ? 16 : 13,
            height: 1.4,
            fontWeight: large ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        for (final s in fact.sources)
          Text(
            s.url == null
                ? 'SOURCE: ${s.title}'
                : 'SOURCE: ${s.title}\n${s.url}',
            style: microStyle.copyWith(fontSize: 8.5),
          ),
      ],
    );
  }
}

/// One receipt: a fact about him, computed from his own log on this phone.
class ReceiptTile extends StatelessWidget {
  const ReceiptTile({
    required this.receipt,
    this.large = false,
    this.factual = false,
    super.key,
  });

  final Receipt receipt;
  final bool large;

  /// Use the plain after-log wording (no taunts, no quotes).
  final bool factual;

  @override
  Widget build(BuildContext context) {
    final text = factual
        ? (receipt.afterLogText ?? receipt.text)
        : receipt.text;
    return Column(
      key: ValueKey('receipt-${receipt.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YOUR RECEIPT · FROM YOUR OWN LOG',
          style: microStyle.copyWith(color: red, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: large ? 17 : 15,
            height: 1.4,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

/// AP’s words carry AP’s signature.
class FriendLineTile extends StatelessWidget {
  const FriendLineTile({required this.line, this.large = false, super.key});

  final FriendLine line;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final sign = friendSignLine(null);
    return Column(
      key: ValueKey('friend-line-${line.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          sign,
          style: microStyle.copyWith(color: cyan, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          line.text,
          style: TextStyle(
            fontSize: large ? 16 : 14,
            height: 1.4,
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

/// Home: the rotating surprise fact, with an AP line every 3rd rotation.
class RealityCheckCard extends ConsumerStatefulWidget {
  const RealityCheckCard({super.key});

  @override
  ConsumerState<RealityCheckCard> createState() => _RealityCheckCardState();
}

class _RealityCheckCardState extends ConsumerState<RealityCheckCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(recoveryProvider).rotateRealityFact();
    });
  }

  @override
  Widget build(BuildContext context) {
    final recovery = ref.watch(recoveryProvider);
    if (!recovery.realityCheck.homeCard) return const SizedBox.shrink();
    final fact = recovery.realityCheck.current;
    final friend = recovery.realityCheck.homeShowsFriend
        ? recovery.realityCheck.currentFriend
        : null;
    final receipt = friend == null ? recovery.homeReceipt : null;
    if (fact == null && friend == null && receipt == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: GlassCard(
        key: const ValueKey('reality-card'),
        accent: friend != null
            ? cyan
            : (receipt != null ? red : realityColor(fact!.category)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('REALITY CHECK', style: eyebrowStyle.copyWith(color: red)),
            const SizedBox(height: 8),
            if (friend != null)
              FriendLineTile(line: friend)
            else if (receipt != null)
              ReceiptTile(receipt: receipt)
            else
              RealityFactTile(fact: fact!, stats: recovery.realityStats),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const ValueKey('reality-all'),
                  onPressed: () => RealityCheckScreen.open(context),
                  child: const Text('ALL FACTS'),
                ),
                TextButton(
                  key: const ValueKey('reality-next'),
                  onPressed: () =>
                      ref.read(recoveryProvider).rotateRealityFact(force: true),
                  child: const Text('NEXT'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Facts and immediate support following a logged use.
Future<void> showRealityAfterLogSheet(
  BuildContext context, {
  RelapseType? type,
}) async {
  final recovery = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(recoveryProvider);
  if (!recovery.realityCheck.afterLog) return;
  final id = await recovery.drawAfterLogFact(type: type);
  final fact = id == null ? null : realityFactsById[id];
  if (fact == null || !context.mounted) return;
  final stats = recovery.realityStats;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.black,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('reality-after-log'),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'LOGGED. NOW READ THIS.',
              style: displayFont(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: red,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 14),
            if (recovery.afterLogReceipt != null) ...[
              ReceiptTile(
                receipt: recovery.afterLogReceipt!,
                large: true,
                factual: true,
              ),
              const SizedBox(height: 14),
              const Divider(color: panelRaised),
              const SizedBox(height: 10),
            ],
            RealityFactTile(
              fact: fact,
              stats: stats,
              large: true,
              plain: type != null && !type.isLean,
            ),
            if (recovery.afterLogFriend != null) ...[
              const SizedBox(height: 16),
              const Divider(color: panelRaised),
              const SizedBox(height: 10),
              FriendLineTile(line: recovery.afterLogFriend!),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('reality-after-log-sos'),
              onPressed: () {
                Navigator.pop(sheet);
                _openSos(context);
              },
              icon: const Icon(Icons.shield_outlined),
              label: const Text('OPEN SOS'),
            ),
            TextButton(
              key: const ValueKey('reality-after-log-done'),
              onPressed: () => Navigator.pop(sheet),
              child: const Text('DONE'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(sheet);
                RealityCheckScreen.open(context);
              },
              child: const Text('ALL FACTS'),
            ),
          ],
        ),
      ),
    ),
  );
}

void _openSos(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const EmergencyScreen(),
      fullscreenDialog: true,
    ),
  );
}

class WeekOneReceiptCard extends ConsumerWidget {
  const WeekOneReceiptCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receipt = ref.watch(recoveryProvider).weekOneReceipt;
    if (receipt == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        key: const ValueKey('week-one-receipt'),
        accent: red,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'THE WEEK-ONE PATTERN',
              style: eyebrowStyle.copyWith(color: red),
            ),
            const SizedBox(height: 8),
            Text(receipt),
            TextButton(
              onPressed: () => _openSos(context),
              child: const Text('OPEN SOS'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> showCravingOverride(
  BuildContext context, {
  required int intensity,
  required ReceiptCount? cravings,
  required ReceiptCount? sos,
}) async {
  final open = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => KeyboardSafeScroll(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          key: const ValueKey('craving-override'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'CRAVING $intensity / 10',
              style: eyebrowStyle.copyWith(color: red),
            ),
            const SizedBox(height: 10),
            Text(
              cravings != null && cravings.total > 0
                  ? '${cravings.count} of ${cravings.total} logged cravings at 8 or higher were followed by a logged use within 3 hours.'
                  : 'You logged a strong craving. Open SOS while you can still change the next move.',
            ),
            if (sos != null && sos.total > 0) ...[
              const SizedBox(height: 8),
              Text(
                'After opening SOS, ${sos.total - sos.count} of ${sos.total} sessions had no use logged in the next 3 hours.',
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Step away from the purchase. If you’re sober and steady, walk outside for ten minutes or sit with someone you trust.',
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.pop(sheet, true),
              icon: const Icon(Icons.shield_outlined),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('OPEN SOS'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheet, false),
              child: const Text('CONTINUE'),
            ),
          ],
        ),
      ),
    ),
  );
  if (open == true && context.mounted) {
    _openSos(context);
    return true;
  }
  return false;
}
