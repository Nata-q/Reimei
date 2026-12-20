import '../storage/identity_repository.dart';
import '../storage/unread_messages_repository.dart';
import 'message_notifications.dart';

/// Coordonne seulement la lecture locale et les alertes après insertion.
/// Aucune dépendance au contenu, au chiffrement ou au transport.
class MessageAlerts {
  MessageAlerts(this._unread, this._identity, this._notifications);

  final UnreadMessagesRepository _unread;
  final IdentityRepository _identity;
  final MessageNotifications _notifications;
  String? _activeConversationId;

  /// La route visible ET le cycle de vie déterminent le fil ouvert.
  /// Un onglet conservé hors écran ne doit pas marquer ses messages comme lus.
  Future<void> setActiveConversation(String? id) async {
    _activeConversationId = id;
    if (id != null) await _markRead(id);
  }

  Future<void> _markRead(String id) async {
    final identity = await _identity.loadOrCreate();
    if (_activeConversationId != id) return;
    await _unread.markConversationRead(id, identity.id);
    await _cancelSafely(id);
  }

  Future<void> _cancelSafely(String id) async {
    try {
      await _notifications.cancel(id);
    } catch (_) {
      // Une notification indisponible ne doit pas empêcher la lecture locale.
    }
  }

  /// Appelé une fois, après commit d'un nouveau message reçu et connu.
  Future<void> received(String conversationId, String contactName) async {
    if (_activeConversationId == conversationId) {
      await _markRead(conversationId);
    }
    try {
      // Le pont Android mémorise la demande, y compris si elle est refusée.
      if (!await _notifications.requestPermissionOnce()) return;
    } catch (_) {
      return;
    }
    // L'utilisateur peut avoir ouvert le fil pendant le dialogue Android.
    if (_activeConversationId == conversationId) {
      await _markRead(conversationId);
      return;
    }
    final identity = await _identity.loadOrCreate();
    if (!await _unread.hasUnread(conversationId, identity.id)) return;
    try {
      await _notifications.show(
        conversationId: conversationId,
        contactName: contactName,
      );
      // Évite une alerte résiduelle en cas d'ouverture pendant l'appel natif.
      if (_activeConversationId == conversationId ||
          !await _unread.hasUnread(conversationId, identity.id)) {
        await _cancelSafely(conversationId);
      }
    } catch (_) {
      // Refus, canal désactivé ou OS indisponible : le compteur persiste.
    }
  }
}
