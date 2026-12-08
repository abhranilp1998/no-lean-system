import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/reflection_crypto.dart';

abstract interface class ReflectionKeyStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android Keystore-backed secure storage, next to the PIN hash.
class SecureReflectionKeyStorage implements ReflectionKeyStorage {
  SecureReflectionKeyStorage([FlutterSecureStorage? storage])
    : _s =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(storageNamespace: 'no_lean_reflection'),
          );

  final FlutterSecureStorage _s;

  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

/// In-memory storage (tests).
class MemoryReflectionKeyStorage implements ReflectionKeyStorage {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

class ReflectionKey {
  const ReflectionKey({required this.keyId, required this.key, this.wrap});

  final String keyId;
  final Uint8List key;
  final ReflectionKeyWrap? wrap;
}

/// Holds this phone's reflection key. Fails safe: if secure storage can't be
/// used, it reports "no key" and reflections stay plain rather than half
/// sealed or lost.
class ReflectionVault {
  ReflectionVault({
    ReflectionKeyStorage? storage,
    this.rounds = defaultReflectionPbkdf2Rounds,
  }) : _storage = storage ?? SecureReflectionKeyStorage();

  final ReflectionKeyStorage _storage;
  final int rounds;
  static const _slot = 'reflection_key_v1';
  final Map<String, Uint8List> _session = {};

  Future<ReflectionKey?> localKey() async {
    try {
      final raw = await _storage.read(_slot);
      if (raw == null) return null;
      final j = jsonDecode(raw);
      if (j is! Map || j['kid'] is! String) return null;
      final key = base64Url.decode(base64Url.normalize(j['key'] as String));
      if (key.length != reflectionKeyBytes) return null;
      return ReflectionKey(
        keyId: j['kid'] as String,
        key: Uint8List.fromList(key),
        wrap: ReflectionKeyWrap.tryFromJson(j['w']),
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> _store(ReflectionKey k) async {
    try {
      await _storage.write(
        _slot,
        jsonEncode({
          'kid': k.keyId,
          'key': base64Url.encode(k.key),
          if (k.wrap != null) 'w': k.wrap!.toJson(),
        }),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// This phone's key, made on first use. [pin] (when known) adds or
  /// refreshes the PIN-wrapped copy that lets a backup open elsewhere.
  Future<ReflectionKey?> ensure({String? pin}) async {
    final existing = await localKey();
    final hasPin = pin != null && pin.isNotEmpty;
    if (existing != null && !hasPin) return existing;
    final key = existing?.key ?? randomReflectionBytes(reflectionKeyBytes);
    final kid = existing?.keyId ?? base64Url.encode(randomReflectionBytes(9));
    // Store the bare key first: if secure storage is unusable, stop here.
    if (existing == null &&
        !await _store(ReflectionKey(keyId: kid, key: key))) {
      return null;
    }
    if (!hasPin) return localKey();
    final next = ReflectionKey(
      keyId: kid,
      key: key,
      wrap: await wrapReflectionKey(key, pin, rounds: rounds),
    );
    return await _store(next) ? next : await localKey();
  }

  Future<void> disable() async {
    try {
      await _storage.delete(_slot);
    } catch (_) {}
    _session.clear();
  }

  void remember(String keyId, Uint8List key) => _session[keyId] = key;

  Future<Uint8List?> keyFor(String keyId) async {
    final local = await localKey();
    if (local != null && local.keyId == keyId) return local.key;
    return _session[keyId];
  }
}
