import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Ende-zu-Ende-Verschlüsselung (Chat, Tour-Link, Standort). Gleiches Verfahren wie Browser (e2e.js) und
/// Server-Test (E2eRef.php): X25519 + HKDF-SHA256 + AES-256-GCM, Umschlag {"v":1,"n","c","k":[{p,e,n,w}]}.
/// Der private Schlüssel bleibt auf diesem Handy (Android Keystore über flutter_secure_storage).
class E2e {
  E2e._();

  static final _x = X25519();
  static final _aes = AesGcm.with256bits();
  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final _info = utf8.encode('mom-watch e2e v1');
  static final _rnd = Random.secure();
  static const _storage = FlutterSecureStorage();

  static SimpleKeyPair? _kp;
  static String? _pub;

  /// Eigener öffentlicher Schlüssel (Base64), null solange nicht geladen.
  static String? get publicKey => _pub;

  static List<int> _bytes(int n) => List<int>.generate(n, (_) => _rnd.nextInt(256));

  /// Schlüssel laden oder einmalig erzeugen.
  static Future<String> ensure() async {
    if (_pub != null) return _pub!;
    String? sk;
    try {
      sk = await _storage.read(key: 'e2e_sk');
    } catch (e) {
      debugPrint('Schlüsselspeicher: $e');
    }
    final seed = sk != null ? base64Decode(sk) : _bytes(32);
    if (sk == null) await _storage.write(key: 'e2e_sk', value: base64Encode(seed));
    return _use(seed);
  }

  static Future<String> _use(List<int> seed) async {
    _kp = await _x.newKeyPairFromSeed(seed);
    _pub = base64Encode((await _kp!.extractPublicKey()).bytes);
    return _pub!;
  }

  /// Nur für Tests: festes Schlüsselpaar statt Speicher.
  @visibleForTesting
  static Future<String> useSeedForTest(List<int> seed) => _use(seed);

  static Future<List<int>> _wrapKey(List<int> shared, List<int> epk, List<int> rpk) async {
    final k = await _hkdf.deriveKey(secretKey: SecretKey(shared), nonce: [...epk, ...rpk], info: _info);
    return k.extractBytes();
  }

  static Future<List<int>> _gcm(List<int> key, List<int> nonce, List<int> data) async {
    final box = await _aes.encrypt(data, secretKey: SecretKey(key), nonce: nonce);
    return [...box.cipherText, ...box.mac.bytes];
  }

  static Future<List<int>> _ungcm(List<int> key, List<int> nonce, List<int> data) async {
    final box = SecretBox(data.sublist(0, data.length - 16), nonce: nonce, mac: Mac(data.sublist(data.length - 16)));
    return _aes.decrypt(box, secretKey: SecretKey(key));
  }

  /// Umschlag für alle angegebenen öffentlichen Schlüssel (Base64).
  static Future<String> seal(List<int> plain, List<String> pubs) async {
    final k = _bytes(32), n = _bytes(12);
    final entries = <Map<String, String>>[];
    for (final p in pubs.toSet()) {
      final rpk = base64Decode(p);
      final e = await _x.newKeyPair();
      final epk = (await e.extractPublicKey()).bytes;
      final shared = await (await _x.sharedSecretKey(keyPair: e, remotePublicKey: SimplePublicKey(rpk, type: KeyPairType.x25519))).extractBytes();
      final wn = _bytes(12);
      final w = await _gcm(await _wrapKey(shared, epk, rpk), wn, k);
      entries.add({'p': p, 'e': base64Encode(epk), 'n': base64Encode(wn), 'w': base64Encode(w)});
    }
    return jsonEncode({'v': 1, 'n': base64Encode(n), 'c': base64Encode(await _gcm(k, n, plain)), 'k': entries});
  }

  static Future<String> sealJson(Object value, List<String> pubs) => seal(utf8.encode(jsonEncode(value)), pubs);

  /// Umschlag öffnen. Null, wenn er nicht für dieses Handy ist oder beschädigt.
  static Future<List<int>?> open(String env) async {
    try {
      await ensure();
      final j = jsonDecode(env) as Map<String, dynamic>;
      for (final e in (j['k'] as List).cast<Map>()) {
        if (e['p'] != _pub) continue;
        final epk = base64Decode(e['e'] as String);
        final shared = await (await _x.sharedSecretKey(keyPair: _kp!, remotePublicKey: SimplePublicKey(epk, type: KeyPairType.x25519))).extractBytes();
        final k = await _ungcm(await _wrapKey(shared, epk, base64Decode(_pub!)), base64Decode(e['n'] as String), base64Decode(e['w'] as String));
        return await _ungcm(k, base64Decode(j['n'] as String), base64Decode(j['c'] as String));
      }
    } catch (e) {
      debugPrint('E2E: nicht lesbar ($e)');
    }
    return null;
  }

  static final _opened = <String, Map<String, dynamic>>{};

  /// Derselbe Umschlag kommt mit jedem Stand wieder: nur einmal entschlüsseln (rechnet sonst jedes Mal neu).
  static Future<Map<String, dynamic>?> openJson(String? env) async {
    if (env == null || env.isEmpty) return null;
    final hit = _opened[env];
    if (hit != null) return Map.of(hit);
    final raw = await open(env);
    if (raw == null) return null;
    try {
      final j = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      if (_opened.length >= 100) _opened.remove(_opened.keys.first);
      _opened[env] = j;
      return Map.of(j);
    } catch (_) {
      return null;
    }
  }

  /// Datei mit eigenem Schlüssel verschlüsseln; Schlüssel und Nonce kommen in den Nachrichten-Umschlag.
  static Future<({List<int> blob, String key, String nonce})> sealFile(List<int> data) async {
    final k = _bytes(32), n = _bytes(12);
    return (blob: await _gcm(k, n, data), key: base64Encode(k), nonce: base64Encode(n));
  }

  static Future<List<int>?> openFile(List<int> blob, String key, String nonce) async {
    try {
      return await _ungcm(base64Decode(key), base64Decode(nonce), blob);
    } catch (_) {
      return null;
    }
  }
}
