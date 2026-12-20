import 'package:flutter/services.dart';

/// Cette frontière ne reçoit aucun texte de message, ni blob à déchiffrer.
abstract class MessageNotifications {
  Future<bool> requestPermissionOnce();
  Future<void> show({
    required String conversationId,
    required String contactName,
  });
  Future<void> cancel(String conversationId);
}

class AndroidMessageNotifications implements MessageNotifications {
  static const channel = MethodChannel('app.reimei/message_notifications');

  @override
  Future<bool> requestPermissionOnce() async =>
      await channel.invokeMethod<bool>('requestPermissionOnce') ?? false;

  @override
  Future<void> show({
    required String conversationId,
    required String contactName,
  }) => channel.invokeMethod<void>('show', {
    'conversationId': conversationId,
    'contactName': contactName,
  });

  @override
  Future<void> cancel(String conversationId) =>
      channel.invokeMethod<void>('cancel', {'conversationId': conversationId});
}

/// Web/iOS/tests hôte : les compteurs restent disponibles, sans API Android.
class NoMessageNotifications implements MessageNotifications {
  @override
  Future<bool> requestPermissionOnce() async => false;

  @override
  Future<void> show({
    required String conversationId,
    required String contactName,
  }) async {}

  @override
  Future<void> cancel(String conversationId) async {}
}
