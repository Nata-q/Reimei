import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'crypto/crypto_service.dart';
import 'mesh/mesh_transport.dart';
import 'mesh/stub_mesh_transport.dart';
import 'models/identity.dart';
import 'storage/database.dart';
import 'storage/messages_repository.dart';

/// Base SQLite Drift (une instance app-wide).
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Repository Drift conversations / messages.
final messagesRepositoryProvider = Provider<MessagesRepository>((ref) {
  return MessagesRepository(ref.watch(appDatabaseProvider));
});

/// Liste des conversations (refresh via [Ref.invalidate]).
final conversationsProvider = FutureProvider<List<Conversation>>((ref) {
  return ref.watch(messagesRepositoryProvider).getConversations();
});

/// Chiffrement E2E.
final cryptoServiceProvider = Provider<CryptoService>((ref) {
  return CryptoService();
});

/// Transport mesh — stub aujourd'hui, BLE demain (même interface).
final meshTransportProvider = Provider<MeshTransport>((ref) {
  final stub = StubMeshTransport();
  ref.onDispose(stub.dispose);
  return stub;
});

/// Identité locale placeholder (pas encore bootstrap Drift / clés).
///
/// Extension : charger ou créer via [CryptoService.generateKeyPair] + table
/// [StoredIdentities], puis sécuriser la clé privée hors SQLite.
final localIdentityProvider = Provider<LocalIdentity>((ref) {
  return const LocalIdentity(
    id: 'local-placeholder',
    displayName: 'Moi',
    publicKeyFingerprint: '--------',
  );
});
