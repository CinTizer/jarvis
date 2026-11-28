import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../settings/app_settings.dart';
import 'tts_client.dart';

/// Распознавание речи, нейросетевая озвучка с ПК и запасной системный TTS.
class SpeechService {
  SpeechService({TtsClient? ttsClient}) : _ttsClient = ttsClient ?? TtsClient();

  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final TtsClient _ttsClient;
  AudioPlayer? _player;

  bool _sttReady = false;
  bool _ttsReady = false;
  bool _serverVoiceAvailable = true;

  AppSettings _settings = const AppSettings();
  final List<String> _queue = [];
  String _sentenceBuffer = '';
  bool _draining = false;
  bool _cancelled = false;
  int _generation = 0;
  Completer<void>? _playCompleter;

  void Function(bool speaking)? onSpeakingChanged;
  void Function(String status)? onStatus;

  static final RegExp _sentenceBoundary = RegExp(r'[.!?…]+(?=\s)');

  bool get isListening => _stt.isListening;

  void configure(AppSettings settings) {
    _settings = settings;
  }

  // ---------------------------------------------------------------------------
  // Распознавание речи
  // ---------------------------------------------------------------------------

  Future<bool> ensureListeningReady() async {
    if (_sttReady) return true;

    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      debugPrint('Микрофон запрещён: $status');
      return false;
    }

    _sttReady = await _stt.initialize(
      onError: (SpeechRecognitionError error) {
        debugPrint('STT error: ${error.errorMsg}');
      },
      onStatus: (status) {
        debugPrint('STT status: $status');
        onStatus?.call(status);
      },
      debugLogging: false,
    );
    return _sttReady;
  }

  Future<void> listen({
    required void Function(String text, bool isFinal) onResult,
    required void Function(String message) onError,
    String localeId = 'ru_RU',
  }) async {
    if (!_sttReady) {
      onError('Распознавание речи недоступно на этом устройстве.');
      return;
    }
    await abortReply();
    try {
      await _stt.listen(
        onResult: (result) =>
            onResult(result.recognizedWords, result.finalResult),
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          listenFor: const Duration(seconds: 60),
          pauseFor: const Duration(seconds: 4),
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: true,
        ),
      );
    } catch (error) {
      onError('Не удалось начать запись: $error');
    }
  }

  Future<void> stopListening() => _stt.stop();

  Future<void> cancelListening() => _stt.cancel();

  // ---------------------------------------------------------------------------
  // Озвучка
  // ---------------------------------------------------------------------------

  /// Вызывается перед началом генерации ответа.
  void beginReply() {
    _generation++;
    _cancelled = false;
    _serverVoiceAvailable = true;
    _queue.clear();
    _sentenceBuffer = '';
    _draining = false;
    _stopPlayback();
    unawaited(_tts.stop());
  }

  /// Принимает очередной кусок стриминга и нарезает его на фразы.
  void feedDelta(String delta) {
    if (!_settings.ttsEnabled || _cancelled) return;
    _sentenceBuffer += delta;

    // Нейроголос стартует с первой законченной фразы, не дожидаясь конца.
    if (!_settings.useServerVoice) return;

    while (true) {
      final match = _sentenceBoundary.firstMatch(_sentenceBuffer);
      if (match == null) break;
      final sentence = _sentenceBuffer.substring(0, match.end).trim();
      _sentenceBuffer = _sentenceBuffer.substring(match.end);
      _enqueue(sentence);
    }

    // Страховка от очень длинных фраз без знаков препинания.
    if (_sentenceBuffer.length > 280) {
      var cut = _sentenceBuffer.lastIndexOf(' ', 250);
      if (cut < 140) cut = _sentenceBuffer.length;
      final chunk = _sentenceBuffer.substring(0, cut).trim();
      _sentenceBuffer = _sentenceBuffer.substring(cut);
      _enqueue(chunk);
    }
  }

  /// Вызывается после завершения генерации.
  void endReply({String? fullText}) {
    if (!_settings.ttsEnabled || _cancelled) {
      _sentenceBuffer = '';
      return;
    }

    if (!_settings.useServerVoice) {
      final text = (fullText ?? _sentenceBuffer).trim();
      _sentenceBuffer = '';
      _enqueue(text);
      return;
    }

    final rest = _sentenceBuffer.trim();
    _sentenceBuffer = '';
    _enqueue(rest);
  }

  /// Прерывает озвучку и очищает очередь (ошибка, отмена, новый запрос).
  Future<void> abortReply() async {
    _cancelled = true;
    _queue.clear();
    _sentenceBuffer = '';
    _stopPlayback();
    try {
      await _tts.stop();
    } catch (_) {
      // TTS мог быть ещё не инициализирован
    }
    _setSpeaking(false);
  }

  /// Озвучить произвольный текст (повтор сообщения, проверка голоса).
  Future<void> speakText(String text) async {
    beginReply();
    final clean = _cleanForSpeech(text);
    if (clean.isNotEmpty) _enqueue(clean);
  }

  Future<void> stopSpeaking() => abortReply();

  void _enqueue(String raw) {
    final text = _cleanForSpeech(raw);
    if (text.isEmpty || _cancelled) return;
    _queue.add(text);
    if (!_draining) {
      unawaited(_drain(_generation));
    }
  }

  Future<void> _drain(int generation) async {
    if (_draining) return;
    _draining = true;
    _setSpeaking(true);

    while (generation == _generation &&
        !_cancelled &&
        _queue.isNotEmpty) {
      final text = _queue.removeAt(0);
      var spoken = false;

      if (_settings.useServerVoice && _serverVoiceAvailable) {
        try {
          final bytes = await _ttsClient.synthesize(
            _settings,
            text: text,
            voice: _settings.voiceId,
            rate: _settings.speechRate,
          );
          if (generation != _generation || _cancelled) break;
          await _playBytes(bytes);
          spoken = true;
        } catch (error) {
          debugPrint('Нейроголос недоступен: $error');
          _serverVoiceAvailable = false;
        }
      }

      if (generation != _generation || _cancelled) break;

      if (!spoken) {
        await _speakDevice(text);
      }
    }

    if (generation != _generation) return;
    _draining = false;
    _setSpeaking(false);
  }

  /// Сервер отдаёт MP3 (нейроголос) или WAV (резервный Piper).
  String _mimeFor(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return 'audio/wav';
    }
    return 'audio/mpeg';
  }

  Future<void> _playBytes(Uint8List bytes) async {
    final player = _player ??= AudioPlayer();
    final completer = Completer<void>();
    _playCompleter = completer;

    late StreamSubscription<void> subscription;
    subscription = player.onPlayerComplete.listen((_) {
      if (!completer.isCompleted) completer.complete();
    });

    try {
      await player.setReleaseMode(ReleaseMode.stop);
      await player.play(BytesSource(bytes, mimeType: _mimeFor(bytes)));
      await completer.future.timeout(
        const Duration(seconds: 180),
        onTimeout: () {},
      );
    } catch (error) {
      debugPrint('Ошибка воспроизведения: $error');
      rethrow;
    } finally {
      await subscription.cancel();
      if (identical(_playCompleter, completer)) {
        _playCompleter = null;
      }
    }
  }

  void _stopPlayback() {
    final player = _player;    if (player != null) {
      unawaited(player.stop());
    }
    final completer = _playCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    _playCompleter = null;
  }

  Future<void> _speakDevice(String text) async {
    await _ensureDeviceTts();
    try {
      _setSpeaking(true);
      await _tts.speak(text);
    } catch (error) {
      debugPrint('Ошибка системного TTS: $error');
    }
  }

  Future<void> _ensureDeviceTts() async {
    final deviceRate = (_settings.speechRate * 0.5).clamp(0.1, 1.0);
    if (!_ttsReady) {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      await _tts.setLanguage(_settings.localeId.replaceAll('_', '-'));
      _ttsReady = true;
    }
    await _tts.setSpeechRate(deviceRate);
  }

  void _setSpeaking(bool speaking) {
    onSpeakingChanged?.call(speaking);
  }

  String _cleanForSpeech(String raw) {
    return raw
        .replaceAll(RegExp(r'[`*_#>~|]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> dispose() async {
    await abortReply();
    await _player?.dispose();
    _ttsClient.dispose();
  }
}
