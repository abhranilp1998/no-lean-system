import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../withdrawal/presentation/withdrawal_guide_screen.dart';
import '../domain/taper_guide.dart';
import 'taper_widgets.dart';

/// Offline safety and withdrawal guide for the self taper.
class TaperGuideScreen extends StatelessWidget {
  const TaperGuideScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const TaperGuideScreen()));

  @override
  Widget build(BuildContext context) {
    Widget card(String title, Color color, List<Widget> children, {Key? key}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassCard(
            key: key,
            accent: color,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                taperEyebrow(title, color),
                const SizedBox(height: 8),
                ...children,
              ],
            ),
          ),
        );
    Widget phases(List<TaperPhase> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.when,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.what,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Safety and what to expect')),
      body: ListView(
        key: const ValueKey('taper-guide'),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: [
          const TaperSafetyCard(),
          const SizedBox(height: 12),
          const TaperBenzoNote(),
          const SizedBox(height: 12),
          card('WHEN TO PRESS HOLD', magenta, [
            taperBullets(taperHoldWhen, mark: magenta),
            const Text(
              taperHoldWhy,
              style: TextStyle(color: muted, fontSize: 12.5, height: 1.4),
            ),
          ]),
          card('AFTER EACH CUT', cyan, [
            phases(taperAfterCut),
          ], key: const ValueKey('taper-guide-after-cut')),
          card('NEAR THE END', purple, [phases(taperNearTheEnd)]),
          card('WHAT HELPS', toxic, [
            for (final (title, tip) in taperComfortTips)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      tip,
                      style: const TextStyle(
                        color: muted,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
          ]),
          card('PROMETHAZINE IN THE SYRUP', purple, [
            const Text(
              taperPromethazineNote,
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
          ]),
          card('SEE A DOCTOR', cyan, [taperBullets(taperSeeDoctor)]),
          OutlinedButton.icon(
            icon: const Icon(Icons.healing, size: 18),
            label: const Text('FULL WITHDRAWAL GUIDE + SYMPTOM TIPS'),
            onPressed: () => WithdrawalGuideScreen.open(context),
          ),
          const SizedBox(height: 12),
          const Text(
            taperDisclaimer,
            style: TextStyle(color: muted, fontSize: 11.5, height: 1.4),
          ),
        ],
      ),
    );
  }
}
