import 'dart:async';

import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/models/models.dart';

/// In-memory chat for widget tests (server rules are tested in SQL).
mixin FakeChat {
  String get myId;
  final chatCalls = <String>[];
  final _roomChat = StreamController<RoomChatMessage>.broadcast();
  final _public = StreamController<PublicChatEvent>.broadcast();
  final List<PublicMessage> publicHistory = [];
  final Set<String> mutedIds = {};
  int _nextId = 100;

  /// Another player says something in the room.
  void roomSays(String userId, String presetId) => _roomChat.add(
    RoomChatMessage(
      id: _nextId++,
      userId: userId,
      presetId: presetId,
      createdAt: DateTime.now(),
    ),
  );

  /// Someone writes in the public chat.
  void publicSays(String userId, String name, String body) => _public.add(
    PublicMessageAdded(
      PublicMessage(
        id: _nextId++,
        userId: userId,
        name: name,
        body: body,
        createdAt: DateTime.now(),
      ),
    ),
  );

  Future<void> sendRoomChat(String roomId, String presetId) async {
    chatCalls.add('room $presetId');
    roomSays(myId, presetId);
  }

  Future<void> sendRoomText(String roomId, String text) async {
    chatCalls.add('room-text $text');
    _roomChat.add(
      RoomChatMessage(
        id: _nextId++,
        userId: myId,
        body: text,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<bool> roomChatTyped(String roomId) async => true;

  Future<void> shareRoomToChat(String roomId) async =>
      chatCalls.add('share $roomId');

  Future<List<RoomChatMessage>> roomChatHistory(String roomId) async =>
      const [];

  Stream<RoomChatMessage> roomChat(String roomId) => _roomChat.stream;

  Future<List<PublicMessage>> publicChatHistory() async => publicHistory;

  Stream<PublicChatEvent> publicChat() => _public.stream;

  Future<void> closePublicChat() async {}

  Future<void> sendPublicChat(String text, {int? replyTo}) async {
    chatCalls.add('public $text');
    publicSays(myId, 'أنا', text);
  }

  Future<void> reportMessage(int messageId, {String? reason}) async =>
      chatCalls.add('report $messageId');

  final List<NewsItem> news = [];

  Future<List<NewsItem>> newsFeed() async => news;

  Future<void> remindNews(String newsId, {bool wants = true}) async =>
      chatCalls.add('remind $newsId $wants');

  Future<List<MutedUser>> mutedUsers() async => [
    for (final id in mutedIds) MutedUser(userId: id, name: id),
  ];

  Future<void> mute(String userId) async => mutedIds.add(userId);

  Future<void> unmute(String userId) async => mutedIds.remove(userId);
}

BackendFailure chatRefusal(String reason) =>
    BackendFailure(reason, code: '22023');
