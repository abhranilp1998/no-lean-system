import '../../settings/services/trusted_contact_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../companion/presentation/companion_common.dart';
import '../../recovery/application/recovery_provider.dart';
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
    super.key,
  });

  final RealityFact fact;
  final RealityStats stats;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final color = realityColor(fact.category);
    final personal = isPersonal(fact, stats);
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
          renderFact(fact, stats),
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

/// The saved SOS / trusted contact name, ignoring the service's placeholder.
String? contactDisplayName(TrustedContact? contact) {
  final name = contact?.name.trim() ?? '';
  return name.isEmpty || name == 'Trusted contact' ? null : name;
}

/// A line in AP's own voice, signed "~ AP" or "~ (saved SOS contact name)".
class FriendLineTile extends ConsumerWidget {
  const FriendLineTile({required this.line, this.large = false, super.key});

  final FriendLine line;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = ref.watch(trustedContactProvider).valueOrNull;
    final sign = friendSignLine(contactDisplayName(contact));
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

  void _syncSignature(TrustedContact? contact) {
    final name = friendSignature(contactDisplayName(contact));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(recoveryProvider).setFriendSignatureName(name.trim());
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSignature(ref.read(trustedContactProvider).valueOrNull);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      trustedContactProvider,
      (_, next) => _syncSignature(next.valueOrNull),
    );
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

/// Right after a logged use: one hard fact. No comfort line.
Future<void> showRealityAfterLogSheet(BuildContext context) async {
  final recovery = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(recoveryProvider);
  if (!recovery.realityCheck.afterLog) return;
  final id = await recovery.drawAfterLogFact();
  final fact = id == null ? null : realityFactsById[id];
  if (fact == null || !context.mounted) return;
  final stats = recovery.realityStats;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.black,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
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
            RealityFactTile(fact: fact, stats: stats, large: true),
            if (recovery.realityCheck.friendLines &&
                recovery.realityCheck.currentFriend != null) ...[
              const SizedBox(height: 16),
              const Divider(color: panelRaised),
              const SizedBox(height: 10),
              FriendLineTile(line: recovery.realityCheck.currentFriend!),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('reality-after-log-done'),
              onPressed: () => Navigator.pop(sheet),
              child: const Text('I READ IT'),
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
