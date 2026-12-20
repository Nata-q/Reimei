import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stockage de la graine privée X25519. Jamais dans SQLite.
abstract class PrivateKeyStore {
  Future<Uint8List?> read();
  Future<void> write(Uint8List bytes);
  Future<void> delete();
}

/// Graine privée dans le stockage sécurisé de la plateforme.
///
/// La valeur est le seed en base64, sous la clé [storageKey].
/// `flutter_secure_storage` 9.x est retenu parce que les versions 10+
/// ont retiré `encryptedSharedPreferences`, demandé pour Android.
class SecurePrivateKeyStore implements PrivateKeyStore {
  SecurePrivateKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const storageKey = 'reimei.identity.privateSeed';

  final FlutterSecureStorage _storage;

  @override
  Future<Uint8List?> read() async {
    final encoded = await _storage.read(key: storageKey);
    if (encoded == null || encoded.isEmpty) return null;
    return Uint8List.fromList(base64Decode(encoded));
  }

  @override
  Future<void> write(Uint8List bytes) {
    return _storage.write(key: storageKey, value: base64Encode(bytes));
  }

  @override
  Future<void> delete() => _storage.delete(key: storageKey);
}

/// Stockage mémoire pour les tests. Ne pas utiliser en production.
class MemoryPrivateKeyStore implements PrivateKeyStore {
  Uint8List? _seed;

  @override
  Future<Uint8List?> read() async {
    final seed = _seed;
    if (seed == null) return null;
    return Uint8List.fromList(seed);
  }

  @override
  Future<void> write(Uint8List bytes) async {
    _seed = Uint8List.fromList(bytes);
  }

  @override
  Future<void> delete() async {
    _seed = null;
  }
}
