import 'dart:async';
import 'dart:convert';

import '../domain/reflection_crypto.dart';
import '../domain/reflection_models.dart';
import '../services/reflection_vault.dart';

/// Owns the reflection state for [RecoveryController]: the plain copy in
/// memory and the persisted copy (sealed while a PIN is set). Sealing is
/// async, so the persisted map is prepared before the controller takes its
/// synchronous snapshot.
///
/// Stored shape (`reflection` in state v18+ and backup format 13+):
/// `{v: 1, settings: {...}, content: {...}}` or, with a PIN,
/// `{v: 1, settings: {...}, sealed: {...}}`, plus `pending: [...]` for sealed
/// blobs imported from another phone that still need the PIN to open. Those
/// are kept byte-for-byte so nothing is lost.
class ReflectionKeeper {
  ReflectionKeeper({ReflectionVault? vault})
    : vault = vault ?? ReflectionVault();

  final ReflectionVault vault;

  ReflectionSettings settings = const ReflectionSettings();
  ReflectionContent content = const ReflectionContent();
  List<SealedReflection> pending = const [];

  /// Persisted map; the controller writes it as-is.
  Map<String, dynamic> persisted = const {'v': 1};

  /// True when the persisted copy is sealed.
  bool get sealed => persisted.containsKey('sealed');

  ({
    ReflectionSettings s,
    ReflectionContent c,
    List<SealedReflection> p,
    Map<String, dynamic> j,
  })?
  _previous;

  Future<Map<String, dynamic>> _encode(
    ReflectionSettings s,
    ReflectionContent c,
    List<SealedReflection> p, {
    required bool seal,
  }) async {
    final out = <String, dynamic>{'v': 1, 'settings': s.toJson()};
    if (seal && !c.isEmpty) {
      final key = await vault.ensure();
      if (key != null) {
        final blob = await sealReflectionJson(
          c.toJson(),
          keyId: key.keyId,
          key: key.key,
          wrap: key.wrap,
        );
        out['sealed'] = blob.toJson();
      }
    }
    if (!out.containsKey('sealed') && !c.isEmpty) out['content'] = c.toJson();
    if (p.isNotEmpty) out['pending'] = [for (final x in p) x.toJson()];
    return out;
  }

  /// Reads a stored map. Missing or malformed input loads as empty; a sealed
  /// blob this phone can't open is kept in [pending].
  Future<void> load(Object? raw, {required bool seal}) async {
    final map = raw is Map ? raw : const {};
    settings = ReflectionSettings.fromJson(map['settings']);
    final pend = <SealedReflection>[
      for (final x
          in (map['pending'] is List ? map['pending'] as List : const []))
        ?SealedReflection.tryFromJson(x),
    ];
    var c = ReflectionContent.fromJson(map['content']);
    final blob = SealedReflection.tryFromJson(map['sealed']);
    if (blob != null) {
      final opened = await _open(blob);
      if (opened != null) {
        c = c.merge(opened);
      } else {
        pend.add(blob);
      }
    }
    content = c;
    pending = _dedupe(pend);
    if (settings.enabledAt == null && settings.reminderEnabled) {
      settings = settings.copyWith(enabledAt: DateTime.now());
    }
    persisted = await _encode(settings, content, pending, seal: seal);
    _previous = null;
  }

  Future<ReflectionContent?> _open(SealedReflection blob) async {
    final key = await vault.keyFor(blob.keyId);
    if (key == null) return null;
    final json = await openReflectionJson(blob, key);
    return json == null ? null : ReflectionContent.fromJson(json);
  }

  List<SealedReflection> _dedupe(List<SealedReflection> list) {
    final seen = <String>{};
    return [
      for (final x in list)
        if (seen.add(base64Url.encode(x.data))) x,
    ];
  }

  /// Applies a change. Call inside the controller's transaction.
  Future<void> commit({
    ReflectionSettings? settings,
    ReflectionContent? content,
    required bool seal,
  }) async {
    final s = settings ?? this.settings;
    final c = content ?? this.content;
    final j = await _encode(s, c, pending, seal: seal);
    _previous = (s: this.settings, c: this.content, p: pending, j: persisted);
    this.settings = s;
    this.content = c;
    persisted = j;
  }

  /// Rolls back after a failed write: [raw] is the pre-change persisted map.
  void restore(Object? raw) {
    final prev = _previous;
    if (prev != null && jsonEncode(raw) == jsonEncode(prev.j)) {
      settings = prev.s;
      content = prev.c;
      pending = prev.p;
      persisted = prev.j;
    }
    _previous = null;
  }

  /// Merges a backup's `reflection` map. Plain content merges by ID; a sealed
  /// blob opens with this phone's key, else waits in [pending] for the PIN.
  /// Returns how many sealed blobs are still waiting.
  Future<int> mergeImported(Object? raw, {required bool seal}) async {
    if (raw is! Map) return pending.length;
    var c = content.merge(ReflectionContent.fromJson(raw['content']));
    final waiting = [...pending];
    for (final b in [
      ?SealedReflection.tryFromJson(raw['sealed']),
      for (final x
          in (raw['pending'] is List ? raw['pending'] as List : const []))
        ?SealedReflection.tryFromJson(x),
    ]) {
      final opened = await _open(b);
      if (opened != null) {
        c = c.merge(opened);
      } else {
        waiting.add(b);
      }
    }
    final s = settings.enabledAt == null
        ? ReflectionSettings.fromJson(raw['settings'])
        : settings;
    pending = _dedupe(waiting);
    await commit(settings: s, content: c, seal: seal);
    return pending.length;
  }

  /// Opens pending blobs with the PIN they were sealed under. Returns how
  /// many opened.
  Future<int> unlockPending(String pin, {required bool seal}) async {
    var c = content;
    var opened = 0;
    final still = <SealedReflection>[];
    for (final b in pending) {
      final wrap = b.wrap;
      final key = wrap == null ? null : await unwrapReflectionKey(wrap, pin);
      final json = key == null ? null : await openReflectionJson(b, key);
      if (json == null) {
        still.add(b);
        continue;
      }
      vault.remember(b.keyId, key!);
      c = c.merge(ReflectionContent.fromJson(json));
      opened++;
    }
    pending = still;
    await commit(content: c, seal: seal);
    return opened;
  }

  /// A PIN was set: seal now with this phone's key, and derive the
  /// PIN-wrapped key copy in the background (it rides along from the next
  /// save or export) so a sealed backup can open on a new phone.
  Future<void> protectWithPin(String pin) async {
    await vault.ensure();
    await commit(seal: true);
    unawaited(vault.ensure(pin: pin).then((_) {}, onError: (Object _) {}));
  }

  /// The PIN was removed: store plain and drop the key.
  Future<void> unseal() async {
    await commit(seal: false);
    if (pending.isEmpty) await vault.disable();
  }

  Future<bool> get hasPinWrap async => (await vault.localKey())?.wrap != null;
}
