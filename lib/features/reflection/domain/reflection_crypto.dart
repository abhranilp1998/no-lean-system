import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' hide Hmac;
import 'package:flutter/foundation.dart';

/// Sealing for reflection text while a PIN is set. Same design as the
/// future-self notes vault (PR #44): a random 256-bit key per phone kept in
/// Keystore-backed secure storage, AES-256-GCM with the payload purpose as
/// associated data, and a copy of the key wrapped under a PIN-derived key
/// (PBKDF2-HMAC-SHA256) riding inside each sealed blob so a backup can be
/// opened on a new phone with the PIN. Without the PIN nobody can open it.
const reflectionSealVersion = 1;
const reflectionKeyBytes = 32;
const _nonce = 12;
const _mac = 16;
const defaultReflectionPbkdf2Rounds = 120000;

final _aes = AesGcm.with256bits();
final _rng = Random.secure();

Uint8List randomReflectionBytes(int n) =>
    Uint8List.fromList(List.generate(n, (_) => _rng.nextInt(256)));
String _b64(List<int> b) => base64Url.encode(b);
Uint8List? _unb64(Object? v) {
  if (v is! String) return null;
  try {
    return Uint8List.fromList(base64Url.decode(base64Url.normalize(v)));
  } on FormatException {
    return null;
  }
}

class ReflectionKeyWrap {
  const ReflectionKeyWrap({
    required this.salt,
    required this.rounds,
    required this.wrapped,
  });

  final Uint8List salt;
  final int rounds;
  final Uint8List wrapped;

  Map<String, dynamic> toJson() => {
    's': _b64(salt),
    'i': rounds,
    'k': _b64(wrapped),
  };

  static ReflectionKeyWrap? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final salt = _unb64(json['s']);
    final wrapped = _unb64(json['k']);
    final rounds = json['i'];
    if (salt == null || wrapped == null || rounds is! int) return null;
    if (salt.length < 8 ||
        rounds < 1 ||
        rounds > 2000000 ||
        wrapped.length < _nonce + _mac) {
      return null;
    }
    return ReflectionKeyWrap(salt: salt, rounds: rounds, wrapped: wrapped);
  }
}

class SealedReflection {
  const SealedReflection({required this.keyId, required this.data, this.wrap});

  final String keyId;
  final Uint8List data;
  final ReflectionKeyWrap? wrap;

  Map<String, dynamic> toJson() => {
    'v': reflectionSealVersion,
    'kid': keyId,
    'd': _b64(data),
    if (wrap != null) 'w': wrap!.toJson(),
  };

  static SealedReflection? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final kid = json['kid'];
    final data = _unb64(json['d']);
    if (json['v'] != reflectionSealVersion ||
        kid is! String ||
        kid.isEmpty ||
        data == null ||
        data.length < _nonce + _mac) {
      return null;
    }
    return SealedReflection(
      keyId: kid,
      data: data,
      wrap: ReflectionKeyWrap.tryFromJson(json['w']),
    );
  }
}

Uint8List _pbkdf2(({Uint8List pin, Uint8List salt, int rounds}) a) {
  final hmac = Hmac(sha256, a.pin);
  var u = hmac.convert([...a.salt, 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(u);
  for (var r = 1; r < a.rounds; r++) {
    u = hmac.convert(u).bytes;
    for (var i = 0; i < out.length; i++) {
      out[i] ^= u[i];
    }
  }
  return out;
}

Future<Uint8List> _derive(String pin, Uint8List salt, int rounds) {
  final args = (
    pin: Uint8List.fromList(utf8.encode('nolean-reflection-v1:$pin')),
    salt: salt,
    rounds: rounds,
  );
  return rounds < 5000 ? Future.value(_pbkdf2(args)) : compute(_pbkdf2, args);
}

Future<Uint8List> _enc(List<int> plain, Uint8List key, List<int> aad) async {
  final box = await _aes.encrypt(
    plain,
    secretKey: SecretKey(key),
    nonce: randomReflectionBytes(_nonce),
    aad: aad,
  );
  return Uint8List.fromList(box.concatenation());
}

Future<Uint8List?> _dec(Uint8List data, Uint8List key, List<int> aad) async {
  try {
    final box = SecretBox.fromConcatenation(
      data,
      nonceLength: _nonce,
      macLength: _mac,
    );
    return Uint8List.fromList(
      await _aes.decrypt(box, secretKey: SecretKey(key), aad: aad),
    );
  } catch (_) {
    return null;
  }
}

final _contentAad = utf8.encode('nolean-reflection-content-v1');
final _wrapAad = utf8.encode('nolean-reflection-keywrap-v1');

Future<SealedReflection> sealReflectionJson(
  Map<String, dynamic> json, {
  required String keyId,
  required Uint8List key,
  ReflectionKeyWrap? wrap,
}) async => SealedReflection(
  keyId: keyId,
  data: await _enc(utf8.encode(jsonEncode(json)), key, _contentAad),
  wrap: wrap,
);

/// Null for a wrong key or altered data.
Future<Map<String, dynamic>?> openReflectionJson(
  SealedReflection sealed,
  Uint8List key,
) async {
  final bytes = await _dec(sealed.data, key, _contentAad);
  if (bytes == null) return null;
  try {
    final decoded = jsonDecode(utf8.decode(bytes));
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  } catch (_) {
    return null;
  }
}

Future<ReflectionKeyWrap> wrapReflectionKey(
  Uint8List key,
  String pin, {
  int rounds = defaultReflectionPbkdf2Rounds,
}) async {
  final salt = randomReflectionBytes(16);
  return ReflectionKeyWrap(
    salt: salt,
    rounds: rounds,
    wrapped: await _enc(key, await _derive(pin, salt, rounds), _wrapAad),
  );
}

/// Null for a wrong PIN.
Future<Uint8List?> unwrapReflectionKey(
  ReflectionKeyWrap wrap,
  String pin,
) async {
  final key = await _dec(
    wrap.wrapped,
    await _derive(pin, wrap.salt, wrap.rounds),
    _wrapAad,
  );
  return key != null && key.length == reflectionKeyBytes ? key : null;
}
