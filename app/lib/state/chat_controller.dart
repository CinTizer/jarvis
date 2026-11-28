import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/chat_message.dart';
import '../services/chat_api.dart';
import '../services/speech_service.dart';
import '../settings/settings_store.dart';
import 'conversation_store.dart';

class ChatController extends ChangeNotifier {
  ChatController({
    required this.settingsStore,
    required this.conversation,
    ChatApi? api,
    SpeechService? speech,
  })  : _api = api ?? ChatApi(),
        _speech = speech ?? SpeechService() {
    _speech.onSpeakingChanged = (speaking) {
      if (_isSpeaking != speaking) {
        _isSpeaking = speaking;
        notifyListeners();
      }
    };
  }

  final SettingsStore settingsStore;
  final ConversationStore conversation;
  final ChatApi _api;
  final SpeechService _speech;

  bool _isSending = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  bool _canceled = false;
  String _partialTranscript = '';
  String? _voiceError;
  HealthInfo? _health;

  bool get isSending => _isSending;
  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  String get partialTranscript => _partialTranscript;
  String? get voiceError => _voiceError;
  HealthInfo? get health => _health;
  bool? get serverOnline => _health?.online;

  Future<void> init() async {
    await refreshHealth();
  }

  Future<void> refreshHealth() async {
    final health = await _api.health(settingsStore.settings);
    _health = health;
    notifyListeners();
  }

  Future<void> send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _isSending) return;

    final settings = settingsStore.settings;
    _speech.configure(settings);
    await _speech.stopSpeaking();

    final history = conversation.messages.where((m) => !m.isError).toList();
    conversation.add(role: ChatRole.user, text: text);
    final placeholder = conversation.add(
      role: ChatRole.assistant,
      text: '',
      isStreaming: true,
    );

    _isSending = true;
    _canceled = false;
    _voiceError = null;
    if (settings.ttsEnabled) {
      _speech.beginReply();
    }
    notifyListeners();

    var received = '';
    String? failure;

    try {
      await for (final event in _api.chat(
        settings: settings,
        message: text,
        history: history,
      )) {
        if (_canceled) break;
        if (event.delta != null) {
          received += event.delta!;
          conversation.appendTo(placeholder.id, event.delta!);
          if (settings.ttsEnabled) {
            _speech.feedDelta(event.delta!);
          }
        } else if (event.doneText != null) {
          if (event.doneText!.trim().isNotEmpty) {
            received = event.doneText!;
            conversation.replaceText(placeholder.id, received);
          }
        } else if (event.error != null) {
          failure = event.error;
          break;
        }
      }
    } catch (error) {
      failure = 'Непредвиденная ошибка: $error';
    }

    _isSending = false;

    if (failure != null) {
      await _speech.abortReply();
      final partial = received.trim();
      final message = partial.isEmpty
          ? failure
          : '$partial\n\n⚠️ $failure';
      conversation.replaceText(placeholder.id, message, isError: true);
      unawaited(refreshHealth());
    } else if (_canceled) {
      await _speech.abortReply();
      if (received.trim().isEmpty) {
        conversation.remove(placeholder.id);
      } else {
        conversation.replaceText(placeholder.id, received);
      }
    } else if (received.trim().isEmpty) {
      await _speech.abortReply();
      conversation.replaceText(
        placeholder.id,
        'Ядро вернуло пустой ответ. Попробуйте переформулировать запрос, сэр.',
        isError: true,
      );
    } else {
      conversation.replaceText(placeholder.id, received);
      if (settings.ttsEnabled) {
        _speech.endReply(fullText: received);
      }
    }

    notifyListeners();
  }

  void stopGenerating() {
    if (!_isSending) return;
    _canceled = true;
    unawaited(_speech.abortReply());
    notifyListeners();
  }

  Future<void> startVoice() async {
    if (_isSending || _isListening) return;

    final ready = await _speech.ensureListeningReady();
    if (!ready) {
      _voiceError =
          'Распознавание речи недоступно. Проверьте разрешение на микрофон и '
          'наличие сервиса распознавания Google.';
      notifyListeners();
      return;
    }

    await _speech.stopSpeaking();
    _isListening = true;
    _partialTranscript = '';
    _voiceError = null;
    _speech.onStatus = (status) {
      if (!_isListening) return;
      if (status == 'done' || status == 'notListening') {
        _finishVoice(_partialTranscript);
      }
    };
    notifyListeners();

    await _speech.listen(
      localeId: settingsStore.settings.localeId,
      onResult: (text, isFinal) {
        _partialTranscript = text;
        if (isFinal) {
          _finishVoice(text);
        } else {
          notifyListeners();
        }
      },
      onError: (message) {
        if (!_isListening) return;
        _isListening = false;
        _partialTranscript = '';
        _voiceError = message;
        notifyListeners();
      },
    );
  }

  Future<void> stopVoiceAndSend() async {
    if (!_isListening) return;
    final text = _partialTranscript.trim();
    await _speech.stopListening();
    if (_isListening) {
      _finishVoice(text);
    }
  }

  Future<void> cancelVoice() async {
    if (!_isListening) return;
    _isListening = false;
    _partialTranscript = '';
    await _speech.cancelListening();
    notifyListeners();
  }

  void _finishVoice(String text) {
    if (!_isListening) return;
    _isListening = false;
    _partialTranscript = '';
    notifyListeners();
    final trimmed = text.trim();
    if (trimmed.isNotEmpty) {
      unawaited(send(trimmed));
    }
  }

  void clearVoiceError() {
    if (_voiceError == null) return;
    _voiceError = null;
    notifyListeners();
  }

  Future<void> testVoice() async {
    _speech.configure(settingsStore.settings);
    await _speech.speakText(
      'Системы в норме, сэр. Нейросетевой голосовой модуль работает исправно.',
    );
  }

  Future<void> replay(ChatMessage message) async {
    if (message.text.trim().isEmpty) return;
    _speech.configure(settingsStore.settings);
    await _speech.speakText(message.text);
  }

  Future<void> stopSpeaking() => _speech.stopSpeaking();

  Future<void> clearConversation() async {
    await _speech.abortReply();
    await conversation.clear();
  }

  @override
  void dispose() {
    _api.dispose();
    unawaited(_speech.dispose());
    super.dispose();
  }
}
