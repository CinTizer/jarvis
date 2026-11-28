import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';

class ConversationStore extends ChangeNotifier {
  static const _storageKey = 'jarvis.conversation.v1';
  static const _maxMessages = 200;

  final List<ChatMessage> _messages = [];
  Timer? _saveTimer;
  int _counter = 0;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isEmpty => _messages.isEmpty;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _messages
          ..clear()
          ..addAll(list
              .whereType<Map<String, dynamic>>()
              .map(ChatMessage.fromJson));
      } catch (_) {
        _messages.clear();
      }
    }
    notifyListeners();
  }

  ChatMessage add({required ChatRole role, required String text, bool isStreaming = false}) {
    final message = ChatMessage(
      id: '${DateTime.now().microsecondsSinceEpoch}_${_counter++}',
      role: role,
      text: text,
      createdAt: DateTime.now(),
      isStreaming: isStreaming,
    );
    _messages.add(message);
    _trim();
    _scheduleSave();
    notifyListeners();
    return message;
  }

  void appendTo(String id, String delta) {
    final index = _indexOf(id);
    if (index == -1) return;
    _messages[index] = _messages[index].copyWith(
      text: _messages[index].text + delta,
      isStreaming: true,
    );
    notifyListeners();
  }

  void replaceText(String id, String text, {bool isError = false, bool isStreaming = false}) {
    final index = _indexOf(id);
    if (index == -1) return;
    _messages[index] = _messages[index].copyWith(
      text: text,
      isError: isError,
      isStreaming: isStreaming,
    );
    _scheduleSave();
    notifyListeners();
  }

  void remove(String id) {
    _messages.removeWhere((m) => m.id == id);
    _scheduleSave();
    notifyListeners();
  }

  Future<void> clear() async {
    _messages.clear();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  int _indexOf(String id) => _messages.indexWhere((m) => m.id == id);

  void _trim() {
    if (_messages.length > _maxMessages) {
      _messages.removeRange(0, _messages.length - _maxMessages);
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _persist);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final data = _messages.map((m) => m.toJson()).toList();
    await prefs.setString(_storageKey, jsonEncode(data));
  }
}
