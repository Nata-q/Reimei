import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/mesh/ble_codec.dart';

const bleTestId = 'c5fdf097-9568-4eaf-9338-687096811a3d';

List<Uint8List> testFrames(
  Uint8List bytes, {
  int mtu = 23,
  int transferId = 1,
}) {
  final frames = <Uint8List>[];
  final capacity = mtu - 3 - 12;
  for (var offset = 0; offset < bytes.length; offset += capacity) {
    final end = (offset + capacity).clamp(0, bytes.length);
    final frame = Uint8List(12 + end - offset);
    final header = ByteData.sublistView(frame);
    header.setUint32(0, transferId);
    header.setUint32(4, bytes.length);
    header.setUint32(8, offset);
    frame.setRange(12, frame.length, bytes.sublist(offset, end));
    frames.add(frame);
  }
  return frames;
}

void main() {
  final codec = BleEnvelopeCodec();
  final envelope = BleEnvelope(
    id: bleTestId,
    publicKey: List.generate(32, (i) => i),
    ciphertext: List.generate(1024, (i) => i % 256),
  );

  test('enveloppe round-trip : UUID, clé publique et ciphertext inchangés', () {
    final bytes = codec.encode(envelope);
    expect(bytes.length, 49 + envelope.ciphertext.length);
    expect(bytes.first, 1);
    final decoded = codec.decode(bytes)!;
    expect(decoded.id, envelope.id);
    expect(decoded.publicKey, envelope.publicKey);
    expect(decoded.ciphertext, envelope.ciphertext);
  });

  for (final mtu in [23, 64, 512]) {
    test('réassemblage complet seulement, MTU $mtu', () {
      final frames = testFrames(codec.encode(envelope), mtu: mtu);
      final assembler = BleFrameAssembler();
      for (final frame in frames.take(frames.length - 1)) {
        expect(frame.length, lessThanOrEqualTo(mtu - 3));
        expect(assembler.add('pair', frame), null);
      }
      final complete = assembler.add('pair', frames.last)!;
      expect(codec.decode(complete)!.ciphertext, envelope.ciphertext);
    });
  }

  test(
    'incomplet, hors ordre, version inconnue et taille excessive ignorés',
    () {
      final frames = testFrames(codec.encode(envelope));
      final assembler = BleFrameAssembler();
      expect(assembler.add('a', frames.first), null);
      expect(assembler.add('a', frames[2]), null);
      expect(assembler.add('a', frames.last), null);
      expect(assembler.add('b', Uint8List(12)), null);
      final tooLarge = Uint8List.fromList(frames.first);
      ByteData.sublistView(tooLarge).setUint32(4, 65537);
      expect(assembler.add('b', tooLarge), null);
      final bytes = codec.encode(envelope)..[0] = 2;
      expect(codec.decode(bytes), null);
      expect(codec.decode(Uint8List(48)), null);
    },
  );

  test('fragment dupliqué ignoré et fragments périmés évincés', () {
    final frames = testFrames(codec.encode(envelope));
    final assembler = BleFrameAssembler();
    final now = DateTime(2026);
    assembler.add('a', frames.first, now: now);
    expect(assembler.add('a', frames.first, now: now), null);
    Uint8List? result;
    for (final frame in frames.skip(1)) {
      result = assembler.add('a', frame, now: now);
    }
    expect(codec.decode(result!)!.id, bleTestId);
    assembler.add('a', frames.first, now: now);
    expect(
      assembler.add('a', frames[1], now: now.add(const Duration(seconds: 31))),
      null,
    );
  });
}
