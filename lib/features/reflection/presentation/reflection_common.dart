import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../recovery/application/recovery_controller.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/presentation/relapse_auth_dialog.dart';

/// Shared look for the reflection screens.
class RfPage extends StatelessWidget {
  const RfPage({
    required this.title,
    required this.children,
    this.actions = const [],
    this.bottom,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: ink,
    appBar: AppBar(
      backgroundColor: ink,
      title: Text(
        title,
        style: eyebrowStyle.copyWith(color: Colors.white, fontSize: 13),
      ),
      actions: actions,
    ),
    body: SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: children,
      ),
    ),
    bottomNavigationBar: bottom == null
        ? null
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: bottom,
            ),
          ),
  );
}

class RfLabel extends StatelessWidget {
  const RfLabel(this.text, {this.color = muted, super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(text, style: eyebrowStyle.copyWith(color: color)),
  );
}

/// A titled card of receipt lines.
class RfCard extends StatelessWidget {
  const RfCard({
    required this.title,
    required this.lines,
    this.accent = cyan,
    this.footer,
    super.key,
  });

  final String title;
  final List<String> lines;
  final Color accent;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: GlassCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: eyebrowStyle.copyWith(color: accent)),
          const SizedBox(height: 8),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                l,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
            ),
          ?footer,
        ],
      ),
    ),
  );
}

class RfButton extends StatelessWidget {
  const RfButton(
    this.label, {
    required this.onPressed,
    this.color = cyan,
    this.icon,
    super.key,
  });
  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.black,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: onPressed,
      icon: Icon(icon ?? Icons.arrow_forward, size: 18),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: .6),
      ),
    ),
  );
}

String hm(int minutes) =>
    '${(minutes ~/ 60 % 24).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

Future<int?> pickMinutes(BuildContext context, int initial) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}

/// Reflections are behind the same PIN/biometric check as notes whenever
/// a PIN is set. Returns true when the screen may open.
Future<bool> authorizeReflectionAccess(
  BuildContext context,
  WidgetRef ref,
) async {
  final recovery = ref.read(recoveryProvider);
  var result = await recovery.authorizeReflection();
  if (result == ProtectedActionResult.authenticationRequired &&
      context.mounted) {
    final pin = await showRelapsePinDialog(
      context,
      actionLabel: 'OPEN REFLECTIONS',
    );
    if (pin == null) return false;
    result = await recovery.authorizeReflection(pin: pin, tryBiometrics: false);
  }
  if (result != ProtectedActionResult.completed && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(result.failureMessage)));
  }
  return result == ProtectedActionResult.completed;
}

Future<void> saveOrWarn(
  BuildContext context,
  Future<void> Function() save, {
  String? done,
}) async {
  try {
    await save();
    if (done != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is FormatException
                ? e.message
                : 'Could not save. Nothing was changed.',
          ),
        ),
      );
    }
  }
}

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
