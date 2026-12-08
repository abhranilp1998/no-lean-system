import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'relapse_log_entry.dart';

/// Whether older in-app safety cards offer a shortcut to the SOS contact.
enum MixingSafetyNet { off, contactOnly }

extension MixingSafetyNetCopy on MixingSafetyNet {
  String get label => switch (this) {
    MixingSafetyNet.off => 'Off',
    MixingSafetyNet.contactOnly => 'SOS contact only',
  };

  bool get showsContact => this != MixingSafetyNet.off;
}

const mixingSafetyNetKey = 'mixing_safety_net_v1';
const defaultMixingSafetyNet = MixingSafetyNet.contactOnly;

MixingSafetyNet parseMixingSafetyNet(String? raw) =>
    MixingSafetyNet.values.where((v) => v.name == raw).firstOrNull ??
    defaultMixingSafetyNet;

/// The ready text for "Ping my SOS contact now". Plain, no drama.
const mixingPingText =
    'Hey, I mixed / used and I want someone to know. '
    'Can you call me or come check on me now?';

class MixingSafetyNetNotifier extends AsyncNotifier<MixingSafetyNet> {
  @override
  Future<MixingSafetyNet> build() async {
    final prefs = await SharedPreferences.getInstance();
    return parseMixingSafetyNet(prefs.getString(mixingSafetyNetKey));
  }

  Future<void> set(MixingSafetyNet value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(mixingSafetyNetKey, value.name);
    state = AsyncData(value);
  }
}

final mixingSafetyNetProvider =
    AsyncNotifierProvider<MixingSafetyNetNotifier, MixingSafetyNet>(
      MixingSafetyNetNotifier.new,
    );

/// A save is mixed when it combines codeine with alcohol or benzos, in one
/// entry (lean + alcohol) or across the entries of one save.
bool isMixedSave(Iterable<RelapseType> types) {
  final t = types.toSet();
  if (t.contains(RelapseType.leanPlusAlcohol)) return true;
  final codeine =
      t.contains(RelapseType.fullLean) || t.contains(RelapseType.partial);
  return codeine &&
      (t.contains(RelapseType.alcohol) || t.contains(RelapseType.benzo));
}
