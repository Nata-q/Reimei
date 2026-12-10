import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Service de chiffrement E2E (MVP).
///
/// Utilise le package [cryptography] (X25519 + ChaCha20-Poly1305).
///
/// Points d'extension :
/// - dérivation de clé à partir d'une identité locale persistée ;
/// - rotation / forward secrecy (Double Ratchet ou équivalent) ;
/// - stockage sécurisé des clés privées (Keystore / Keychain).
class CryptoService {
  CryptoService({
    X25519? keyExchange,
    Chacha20? box,
  })  : _keyExchange = keyExchange ?? X25519(),
        _box = box ?? Chacha20.poly1305Aead();

  final X25519 _keyExchange;
  final Chacha20 _box;

  /// Génère une nouvelle paire de clés (identité locale).
  Future<SimpleKeyPair> generateKeyPair() => _keyExchange.newKeyPair();

  /// Empreinte courte (hex) d'une clé publique pour affichage / vérification.
  Future<String> fingerprint(SimplePublicKey publicKey) async {
    final digest = await Sha256().hash(publicKey.bytes);
    final hex = digest.bytes
        .take(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return hex.toUpperCase();
  }

  /// Chiffre un message texte pour un destinataire (clé partagée X25519).
  ///
  /// Retourne nonce || ciphertext (bytes concaténés) — format à stabiliser
  /// avec le protocole mesh.
  Future<Uint8List> encryptUtf8({
    required String plaintext,
    required SimpleKeyPair localKeyPair,
    required SimplePublicKey remotePublicKey,
  }) async {
    final shared = await _keyExchange.sharedSecretKey(
      keyPair: localKeyPair,
      remotePublicKey: remotePublicKey,
    );

    final secretBox = await _box.encrypt(
      utf8.encode(plaintext),
      secretKey: shared,
    );

    return Uint8List.fromList([
      ...secretBox.nonce,
      ...secretBox.cipherText,
      ...secretBox.mac.bytes,
    ]);
  }

  /// Déchiffre un blob produit par [encryptUtf8].
  Future<String> decryptUtf8({
    required List<int> blob,
    required SimpleKeyPair localKeyPair,
    required SimplePublicKey remotePublicKey,
  }) async {
    const nonceLength = 12;
    const macLength = 16;
    if (blob.length < nonceLength + macLength) {
      throw ArgumentError('Blob chiffré trop court');
    }

    final nonce = blob.sublist(0, nonceLength);
    final mac = Mac(blob.sublist(blob.length - macLength));
    final cipherText = blob.sublist(nonceLength, blob.length - macLength);

    final shared = await _keyExchange.sharedSecretKey(
      keyPair: localKeyPair,
      remotePublicKey: remotePublicKey,
    );

    final clear = await _box.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: mac),
      secretKey: shared,
    );
    return utf8.decode(clear);
  }
}
