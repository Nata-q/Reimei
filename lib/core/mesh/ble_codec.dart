import 'dart:typed_data';

/// Unique définition des UUID applicatifs, transmis à Kotlin via start().
/// Service Reimei un saut ; caractéristique WRITE avec réponse + INDICATE.
const reimeiBleServiceUuid = '05a4f901-7712-4c7a-b3a5-62c2e52561aa';
const reimeiBleCharacteristicUuid = '05a4f902-7712-4c7a-b3a5-62c2e52561aa';

class BleEnvelope {
  BleEnvelope({
    required this.id,
    required List<int> publicKey,
    required List<int> ciphertext,
  }) : publicKey = Uint8List.fromList(publicKey),
       ciphertext = Uint8List.fromList(ciphertext);

  final String id;
  final Uint8List publicKey;
  final Uint8List ciphertext;
}

/// Câble seulement : version u8 (1), clé publique 32 octets, UUID 16 octets,
/// puis nonce || ciphertext || mac existant, inchangé. Pas de TTL ni relais.
class BleEnvelopeCodec {
  static const headerLength = 49;
  static const maxLength = 65536;
  static const minLength = headerLength + 28;
  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  Uint8List encode(BleEnvelope envelope) {
    if (envelope.publicKey.length != 32 ||
        !_uuid.hasMatch(envelope.id) ||
        envelope.ciphertext.length < 28 ||
        envelope.ciphertext.length + headerLength > maxLength) {
      throw const FormatException('Paquet Bluetooth invalide ou trop grand.');
    }
    final hex = envelope.id.replaceAll('-', '');
    return Uint8List.fromList([
      1,
      ...envelope.publicKey,
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
      ...envelope.ciphertext,
    ]);
  }

  BleEnvelope? decode(Uint8List bytes) {
    if (bytes.length < minLength || bytes.length > maxLength || bytes[0] != 1) {
      return null;
    }
    final hex = bytes
        .sublist(33, 49)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return BleEnvelope(
      id:
          '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
          '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}',
      publicKey: bytes.sublist(1, 33),
      ciphertext: bytes.sublist(headerLength),
    );
  }
}

/// Framing GATT, big-endian : transferId u32, taille totale u32, offset u32,
/// puis au plus MTU - 3 - 12 octets. Kotlin utilise le même framing à l'envoi ;
/// ce réassembleur est utilisé en production à la réception.
class BleFrameAssembler {
  final _partial = <String, _PartialFrame>{};

  Uint8List? add(String peerId, Uint8List fragment, {DateTime? now}) {
    final time = now ?? DateTime.now();
    _partial.removeWhere(
      (_, value) => time.difference(value.createdAt).inSeconds >= 30,
    );
    if (fragment.length <= 12) return null;
    final header = ByteData.sublistView(fragment);
    final transferId = header.getUint32(0);
    final total = header.getUint32(4);
    final offset = header.getUint32(8);
    final count = fragment.length - 12;
    if (total < BleEnvelopeCodec.minLength ||
        total > BleEnvelopeCodec.maxLength ||
        offset + count > total) {
      _partial.remove(peerId);
      return null;
    }
    var pending = _partial[peerId];
    if (offset == 0 && (pending == null || pending.transferId != transferId)) {
      if (_partial.length >= 16) _partial.remove(_partial.keys.first);
      pending = _PartialFrame(transferId, total, time);
      _partial[peerId] = pending;
    }
    if (pending == null ||
        pending.transferId != transferId ||
        pending.bytes.length != total) {
      return null;
    }
    if (offset < pending.received) return null; // Fragment déjà acquitté.
    if (offset != pending.received) {
      _partial.remove(peerId); // Trou : ne jamais émettre un paquet incomplet.
      return null;
    }
    pending.bytes.setRange(offset, offset + count, fragment.sublist(12));
    pending.received += count;
    if (pending.received != total) return null;
    _partial.remove(peerId);
    return pending.bytes;
  }

  void clear() => _partial.clear();
}

class _PartialFrame {
  _PartialFrame(this.transferId, int size, this.createdAt)
    : bytes = Uint8List(size);
  final int transferId;
  final DateTime createdAt;
  final Uint8List bytes;
  int received = 0;
}
