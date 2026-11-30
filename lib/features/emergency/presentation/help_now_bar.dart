import 'package:flutter/material.dart';

import '../../../core/layout/tab_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glow_button.dart';

/// A fixed entry to the existing SOS flow, above the five shell tabs.
class HelpNowBar extends StatelessWidget {
  const HelpNowBar({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: TabLayout.gutter,
      vertical: 8,
    ),
    child: Tooltip(
      message: 'Open SOS support',
      child: GlowButton(
        key: const ValueKey('shell-help-now'),
        label: 'HELP NOW',
        icon: Icons.sos,
        color: red,
        onTap: onTap,
      ),
    ),
  );
}
