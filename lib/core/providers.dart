import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'crypto/crypto_service.dart';
import 'mesh/ble_mesh_transport.dart';
import 'mesh/message_receiver.dart';
import 'mesh/mesh_platform.dart';
import 'mesh/mesh_transport.dart';
import 'mesh/outbox_worker.dart';
import 'mesh/stub_mesh_transport.dart';
import 'models/identity.dart';
import 'models/ticker_message.dart';
import 'notifications/message_alerts.dart';
import 'notifications/message_notifications.dart';
import 'storage/checkins_repository.dart';
import 'storage/contacts_repository.dart';
import 'storage/database.dart';
import 'storage/identity_repository.dart';
import 'storage/messages_repository.dart';
import 'storage/outbox_repository.dart';
import 'storage/private_key_store.dart';
import 'storage/personal_stock_repository.dart';
import 'storage/resources_repository.dart';
import 'storage/unread_messages_repository.dart';

/// Base SQLite Drift (une instance app-wide).
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Repository Drift conversations / messages.
final messagesRepositoryProvider = Provider<MessagesRepository>((ref) {
  return MessagesRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(identityRepositoryProvider),
    crypto: ref.watch(cryptoServiceProvider),
  );
});

/// Liste des conversations (refresh via [Ref.invalidate]).
final conversationsProvider = FutureProvider<List<Conversation>>((ref) {
  return ref.watch(messagesRepositoryProvider).getConversations();
});

final unreadMessagesRepositoryProvider = Provider<UnreadMessagesRepository>(
  (ref) => UnreadMessagesRepository(ref.watch(appDatabaseProvider)),
);

/// Même flux Drift pour la navigation et la carte d'accueil.
final unreadMessagesCountProvider = StreamProvider<int>((ref) async* {
  final repository = ref.watch(unreadMessagesRepositoryProvider);
  final identity = await ref.watch(localIdentityProvider.future);
  yield* repository.watchCount(identity.id);
});

final messageNotificationsProvider = Provider<MessageNotifications>((ref) {
  return isAndroidDevice
      ? AndroidMessageNotifications()
      : NoMessageNotifications();
});

final messageAlertsProvider = Provider<MessageAlerts>((ref) {
  return MessageAlerts(
    ref.watch(unreadMessagesRepositoryProvider),
    ref.watch(identityRepositoryProvider),
    ref.watch(messageNotificationsProvider),
  );
});

/// Auto-dispose : ne pas conserver le texte déchiffré après fermeture du fil.
final conversationMessagesProvider = StreamProvider.autoDispose
    .family<List<Message>, String>((ref, id) {
      final db = ref.watch(appDatabaseProvider);
      return (db.select(
        db.messages,
      )..where((t) => t.conversationId.equals(id))).watch();
    });

final conversationViewProvider = FutureProvider.autoDispose
    .family<ConversationView, String>((ref, id) {
      ref.watch(contactsProvider);
      ref.watch(localIdentityProvider);
      ref.watch(conversationMessagesProvider(id));
      return ref.watch(messagesRepositoryProvider).readConversation(id);
    });

final resourcesRepositoryProvider = Provider<ResourcesRepository>((ref) {
  return ResourcesRepository(ref.watch(appDatabaseProvider));
});

final resourcesProvider = FutureProvider<List<Resource>>((ref) {
  return ref.watch(resourcesRepositoryProvider).getAll();
});

final personalStockRepositoryProvider = Provider<PersonalStockRepository>((
  ref,
) {
  return PersonalStockRepository(ref.watch(appDatabaseProvider));
});

final personalStockProvider = FutureProvider<PersonalStockSnapshot>((ref) {
  return ref.watch(personalStockRepositoryProvider).load();
});

final resourceCategoriesProvider = FutureProvider<List<StoredResourceCategory>>(
  (ref) {
    return ref.watch(resourcesRepositoryProvider).getCategories();
  },
);

final checkinsRepositoryProvider = Provider<CheckinsRepository>((ref) {
  return CheckinsRepository(ref.watch(appDatabaseProvider));
});

/// Graine privée hors SQLite. Les tests remplacent ce provider.
final privateKeyStoreProvider = Provider<PrivateKeyStore>((ref) {
  return SecurePrivateKeyStore();
});

final identityRepositoryProvider = Provider<IdentityRepository>((ref) {
  return IdentityRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(privateKeyStoreProvider),
    crypto: ref.watch(cryptoServiceProvider),
  );
});

/// Contacts enregistrés uniquement sur cet appareil.
final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  return ContactsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(identityRepositoryProvider),
    crypto: ref.watch(cryptoServiceProvider),
  );
});

final contactsProvider = FutureProvider<List<StoredContact>>((ref) {
  return ref.watch(contactsRepositoryProvider).getAll();
});

/// Identité locale persistée (créée au premier lancement).
final localIdentityProvider = FutureProvider<LocalIdentity>((ref) {
  return ref.watch(identityRepositoryProvider).loadOrCreate();
});

/// Dernier check-in de l'identité locale.
final latestCheckinProvider = FutureProvider<Checkin?>((ref) async {
  final identity = await ref.watch(localIdentityProvider.future);
  return ref.watch(checkinsRepositoryProvider).getLatestFor(identity.id);
});

/// Chiffrement E2E.
final cryptoServiceProvider = Provider<CryptoService>((ref) {
  return CryptoService();
});

/// Messages du bandeau d'accueil.
///
/// Les défauts locaux restent visibles. [TickerMessages.addFromMesh] et
/// [TickerMessages.addManual] permettent d'injecter d'autres sources plus tard.
final tickerMessagesProvider =
    NotifierProvider<TickerMessages, List<TickerMessage>>(TickerMessages.new);

class TickerMessages extends Notifier<List<TickerMessage>> {
  @override
  List<TickerMessage> build() => List<TickerMessage>.of(kDefaultTickerMessages);

  /// Ajoute un message saisi sur l'appareil.
  void addManual(String text) => _append(text, TickerSource.manual);

  /// Ajoute un message reçu via le mesh.
  void addFromMesh(String text) => _append(text, TickerSource.mesh);

  void _append(String text, TickerSource source) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    state = [
      ...state,
      TickerMessage(
        id: '${source.name}-${DateTime.now().microsecondsSinceEpoch}',
        text: trimmed,
        source: source,
      ),
    ];
  }
}

/// Radio native uniquement sur Android ; Web, iOS et tests hôte gardent le stub.
final meshTransportProvider = Provider<MeshTransport>((ref) {
  if (isAndroidDevice) {
    final identity = ref.watch(identityRepositoryProvider);
    final ble = BleMeshTransport(
      ownPublicKey: () async {
        await identity.loadOrCreate();
        return base64Decode(await identity.ownPublicKeyBase64());
      },
    );
    ref.onDispose(ble.dispose);
    return ble;
  }
  final stub = StubMeshTransport();
  ref.onDispose(stub.dispose);
  return stub;
});

final unknownMeshKeysProvider = StateProvider<int>((ref) => 0);

final bleRadioStatusProvider = StreamProvider<BleRadioStatus>((ref) async* {
  final mesh = ref.watch(meshTransportProvider);
  if (mesh is BleMeshTransport) {
    yield mesh.status;
    yield* mesh.statuses;
  } else {
    yield const BleRadioStatus(BleRadioState.stopped);
  }
});

final messageReceiverProvider = Provider<MessageReceiver>((ref) {
  final alerts = ref.watch(messageAlertsProvider);
  return MessageReceiver(
    ref.watch(appDatabaseProvider),
    ref.watch(identityRepositoryProvider),
    crypto: ref.watch(cryptoServiceProvider),
    onUnknownKey: () => ref.read(unknownMeshKeysProvider.notifier).state++,
    onStored: (id, name) {
      // Ne pas bloquer la réception sur une demande de permission Android.
      unawaited(alerts.received(id, name).catchError((Object _) {}));
    },
  );
});

/// Le stub garde son écho de test : seule la radio BLE alimente la réception.
final bleReceptionProvider = Provider<void>((ref) {
  final mesh = ref.watch(meshTransportProvider);
  if (mesh is! BleMeshTransport) return;
  final receiver = ref.watch(messageReceiverProvider);
  Future<void> receive(MeshPacket packet) async {
    try {
      if (await receiver.receive(packet) == ReceiveResult.stored) {
        ref.invalidate(conversationsProvider);
      }
    } catch (_) {
      // Aucun détail de paquet, de clé ni de déchiffrement dans les logs.
    }
  }

  final subscription = mesh.incoming.listen((packet) {
    unawaited(receive(packet));
  });
  ref.onDispose(subscription.cancel);
});

final outboxRepositoryProvider = Provider<OutboxRepository>((ref) {
  return OutboxRepository(ref.watch(appDatabaseProvider));
});

final outboxWorkerProvider = Provider<OutboxWorker>((ref) {
  return OutboxWorker(
    ref.watch(outboxRepositoryProvider),
    ref.watch(meshTransportProvider),
  );
});

/// Activé à la racine : reprise au lancement et après chaque mise en file.
/// Observer les ids pending évite une boucle sur les compteurs d'échecs.
final outboxStartupProvider = Provider<void>((ref) {
  ref.watch(bleReceptionProvider);
  final worker = ref.watch(outboxWorkerProvider);
  Future<void> flushSafely() async {
    try {
      await worker.flush();
    } catch (_) {
      // Une erreur de stockage ne doit pas faire tomber l'accueil.
      // Les lignes persistées seront reprises au prochain lancement.
    }
  }

  final subscription = ref
      .watch(outboxRepositoryProvider)
      .watchPendingIds()
      .listen((ids) {
        if (ids.isNotEmpty) unawaited(flushSafely());
      }, onError: (Object _, StackTrace _) {});
  ref.onDispose(subscription.cancel);
  // Un nouveau voisin réveille les pending, pas les événements répétés du
  // même voisinage. MeshNoPeer n'entraîne donc pas de boucle de tentatives.
  final mesh = ref.watch(meshTransportProvider);
  Set<String> previousPeers = {};
  final peersSubscription = mesh.peers.listen((peers) {
    final hasNewPeer = peers.any((id) => !previousPeers.contains(id));
    previousPeers = peers.toSet();
    if (hasNewPeer) unawaited(flushSafely());
  });
  ref.onDispose(peersSubscription.cancel);
  unawaited(flushSafely());
});
