import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../companion/presentation/companion_common.dart';
import '../../emergency/presentation/emergency_screen.dart';
import '../domain/taper_guide.dart';

Widget taperEyebrow(String text, Color color) =>
    Text(text, style: eyebrowStyle.copyWith(color: color));

Widget taperBullets(List<String> items, {Color mark = muted}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    for (final i in items)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(color: mark, shape: BoxShape.circle),
              ),
            ),
            Expanded(
              child: Text(i, style: const TextStyle(fontSize: 13, height: 1.4)),
            ),
          ],
        ),
      ),
  ],
);

/// The always-visible safety block: mixing, tolerance, warning signs, and
/// a button for his own SOS contact. No helpline numbers.
class TaperSafetyCard extends StatelessWidget {
  const TaperSafetyCard({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      key: const ValueKey('taper-safety-card'),
      accent: red,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.health_and_safety, color: red, size: 18),
              const SizedBox(width: 8),
              taperEyebrow('STAY SAFE', red),
            ],
          ),
          const SizedBox(height: 10),
          taperBullets(
            compact ? taperSafetyRules.take(2).toList() : taperSafetyRules,
            mark: red,
          ),
          const SizedBox(height: 6),
          Text(
            'GET HELP NOW IF YOU SEE',
            style: microStyle.copyWith(color: red),
          ),
          const SizedBox(height: 6),
          taperBullets(
            compact ? taperWarningSigns.take(4).toList() : taperWarningSigns,
            mark: red,
          ),
          Text(
            taperWarningAction,
            style: const TextStyle(fontSize: 12.5, height: 1.4, color: muted),
          ),
          const SizedBox(height: 10),
          const TaperSosButton(),
        ],
      ),
    );
  }
}

/// Calls his own SOS contact; without one, opens SOS mode.
class TaperSosButton extends ConsumerWidget {
  const TaperSosButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = ref.watch(trustedContactProvider).value;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        key: const ValueKey('taper-sos'),
        style: OutlinedButton.styleFrom(
          foregroundColor: red,
          side: const BorderSide(color: red),
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        icon: Icon(contact == null ? Icons.sos : Icons.call, size: 18),
        label: Text(
          contact == null
              ? 'OPEN SOS / MY SOS CONTACT'
              : 'CALL ${contact.name.toUpperCase()} (MY SOS CONTACT)',
        ),
        onPressed: () async {
          if (contact != null) {
            try {
              final ok = await launchUrl(
                Uri(scheme: 'tel', path: contact.phone),
                mode: LaunchMode.externalApplication,
              );
              if (ok) return;
            } catch (_) {}
          }
          if (context.mounted) {
            await Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const EmergencyScreen()));
          }
        },
      ),
    );
  }
}

class TaperBenzoNote extends StatelessWidget {
  const TaperBenzoNote({super.key});

  @override
  Widget build(BuildContext context) => GlassCard(
    key: const ValueKey('taper-benzo-note'),
    accent: purple,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.medication_outlined, color: purple, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              taperEyebrow('BENZOS: DOCTOR ONLY', purple),
              const SizedBox(height: 6),
              const Text(
                taperBenzoNote,
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// A row of tappable choices with plain words.
class TaperScale extends StatelessWidget {
  const TaperScale({
    required this.label,
    required this.words,
    required this.value,
    required this.onChanged,
    required this.color,
    super.key,
  });

  final String label;
  final List<String> words;
  final int? value;
  final ValueChanged<int> onChanged;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: microStyle.copyWith(color: color)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (var i = 0; i < words.length; i++)
            ChoiceChip(
              key: ValueKey('$label-$i'),
              label: Text(words[i]),
              selected: value == i,
              selectedColor: color.withValues(alpha: .25),
              onSelected: (_) => onChanged(i),
            ),
        ],
      ),
    ],
  );
}
