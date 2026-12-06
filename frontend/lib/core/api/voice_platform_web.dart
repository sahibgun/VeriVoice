import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

class VoicePlatformBridge {
  JSObject? _recognition;
  JSObject? _audioContext;
  bool _isListening = false;
  bool _isSpeaking = false;

  bool get isSupported {
    final win = web.window as JSObject;
    final ctor = win.getProperty('SpeechRecognition'.toJS) ??
        win.getProperty('webkitSpeechRecognition'.toJS);
    return ctor != null && !ctor.isUndefinedOrNull;
  }

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;

  /// Unlocks Web Audio playback context on a direct user gesture (click/keydown).
  /// This prevents Chrome from blocking auto-spoken answers under its Autoplay Policy.
  void unlockAudioContext() {
    try {
      final win = web.window as JSObject;
      final ctxCtor = win.getProperty('AudioContext'.toJS) ??
          win.getProperty('webkitAudioContext'.toJS);
      if (ctxCtor != null && !ctxCtor.isUndefinedOrNull) {
        _audioContext ??= (ctxCtor as JSFunction).callAsConstructor<JSObject>();
        final state = (_audioContext!.getProperty('state'.toJS) as JSString?)?.toDart;
        if (state == 'suspended') {
          _audioContext!.callMethod('resume'.toJS);
        }
      }
      // Also pre-warm speech synthesis engine
      web.window.speechSynthesis.resume();
    } catch (_) {}
  }

  /// Starts speech recognition synchronously inside the user's gesture event.
  /// Calls [onTranscript] with live interim text and final text.
  /// Automatically calls [onFinalTranscript] when user finishes speaking.
  Future<bool> startListening({
    required void Function(String liveTranscript, bool isFinal) onTranscript,
    required void Function(String finalTranscript) onFinalTranscript,
    required void Function(String error) onError,
    void Function()? onListeningStarted,
    void Function()? onListeningEnded,
  }) async {
    unlockAudioContext();
    await stopSpeaking();

    try {
      final win = web.window as JSObject;
      final ctor = win.getProperty('SpeechRecognition'.toJS) ??
          win.getProperty('webkitSpeechRecognition'.toJS);
      if (ctor == null || ctor.isUndefinedOrNull) {
        onError('Browser does not support SpeechRecognition. Please use Google Chrome or Edge.');
        return false;
      }

      // Stop previous instance if running
      if (_recognition != null) {
        try {
          _recognition!.callMethod('abort'.toJS);
        } catch (_) {}
        _recognition = null;
      }

      final rec = (ctor as JSFunction).callAsConstructor<JSObject>();
      // continuous = false so Chrome provides a natural speech boundary when user pauses
      rec.setProperty('continuous'.toJS, false.toJS);
      rec.setProperty('interimResults'.toJS, true.toJS);
      rec.setProperty('maxAlternatives'.toJS, 1.toJS);
      rec.setProperty('lang'.toJS, 'en-US'.toJS);

      String lastFinalText = '';
      String lastInterimText = '';

      rec.setProperty(
        'onstart'.toJS,
        ((JSObject _) {
          _isListening = true;
          onListeningStarted?.call();
        }).toJS,
      );

      rec.setProperty(
        'onresult'.toJS,
        ((JSObject event) {
          final results = event.getProperty('results'.toJS) as JSObject?;
          if (results == null) return;
          final len = (results.getProperty('length'.toJS) as JSNumber).toDartInt;
          
          final finalBuffer = StringBuffer();
          final interimBuffer = StringBuffer();

          for (var i = 0; i < len; i++) {
            final item = results.getProperty(i.toString().toJS) as JSObject?;
            if (item == null) continue;
            final isFinal = (item.getProperty('isFinal'.toJS) as JSBoolean?)?.toDart ?? false;
            final alt = item.getProperty('0'.toJS) as JSObject?;
            final transcript = (alt?.getProperty('transcript'.toJS) as JSString?)?.toDart ?? '';
            
            if (isFinal) {
              if (finalBuffer.isNotEmpty) finalBuffer.write(' ');
              finalBuffer.write(transcript);
            } else {
              if (interimBuffer.isNotEmpty) interimBuffer.write(' ');
              interimBuffer.write(transcript);
            }
          }

          final finalPart = finalBuffer.toString().trim();
          final interimPart = interimBuffer.toString().trim();
          
          if (finalPart.isNotEmpty) {
            lastFinalText = finalPart;
            onTranscript(finalPart, true);
          } else if (interimPart.isNotEmpty) {
            lastInterimText = interimPart;
            onTranscript(interimPart, false);
          }
        }).toJS,
      );

      rec.setProperty(
        'onerror'.toJS,
        ((JSObject event) {
          _isListening = false;
          final errStr = (event.getProperty('error'.toJS) as JSString?)?.toDart ?? 'unknown';
          
          String humanMessage;
          switch (errStr) {
            case 'not-allowed':
            case 'service-not-allowed':
              humanMessage = 'Microphone permission denied. Please allow microphone access in your browser.';
              break;
            case 'no-speech':
              humanMessage = 'No speech detected. Please speak closer to your microphone.';
              break;
            case 'audio-capture':
              humanMessage = 'No working microphone found on your system.';
              break;
            case 'network':
              humanMessage = 'Speech recognition network error. Check your internet connection.';
              break;
            case 'aborted':
              return; // Normal user cancellation
            default:
              humanMessage = 'Microphone error: $errStr';
          }
          onError(humanMessage);
        }).toJS,
      );

      rec.setProperty(
        'onend'.toJS,
        ((JSObject _) {
          _isListening = false;
          onListeningEnded?.call();
          final resolved = lastFinalText.isNotEmpty ? lastFinalText : lastInterimText;
          if (resolved.trim().isNotEmpty) {
            onFinalTranscript(resolved.trim());
          }
        }).toJS,
      );

      // Call start() directly on user gesture
      rec.callMethod('start'.toJS);
      _recognition = rec;
      return true;
    } catch (e) {
      _isListening = false;
      onError('Failed to initiate microphone: $e');
      return false;
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    if (_recognition != null) {
      try {
        _recognition!.callMethod('stop'.toJS);
      } catch (_) {}
      _recognition = null;
    }
  }

  Future<void> abortListening() async {
    _isListening = false;
    if (_recognition != null) {
      try {
        _recognition!.callMethod('abort'.toJS);
      } catch (_) {}
      _recognition = null;
    }
  }

  /// Speaks text using Web SpeechSynthesis.
  /// Automatically strips markdown, citations, and URLs so speech sounds natural.
  Future<void> speak(String text, {void Function()? onDone}) async {
    final cleanText = _cleanTextForSpeech(text);
    if (cleanText.trim().isEmpty) {
      onDone?.call();
      return;
    }

    try {
      final synth = web.window.speechSynthesis;
      synth.cancel();

      _isSpeaking = true;
      final utterance = web.SpeechSynthesisUtterance(cleanText);
      utterance.rate = 1.05;
      utterance.pitch = 1.0;
      utterance.lang = 'en-US';

      // Pick best English voice if available
      try {
        final voices = synth.getVoices();
        for (var i = 0; i < voices.length; i++) {
          final v = voices[i];
          if (v.lang.startsWith('en') && (v.name.contains('Google') || v.name.contains('Natural') || v.name.contains('Samantha'))) {
            utterance.voice = v;
            break;
          }
        }
      } catch (_) {}

      utterance.onend = ((web.Event _) {
        _isSpeaking = false;
        onDone?.call();
      }).toJS;

      utterance.onerror = ((web.Event _) {
        _isSpeaking = false;
        onDone?.call();
      }).toJS;

      synth.speak(utterance);
    } catch (e) {
      _isSpeaking = false;
      onDone?.call();
    }
  }

  Future<void> stopSpeaking() async {
    _isSpeaking = false;
    try {
      web.window.speechSynthesis.cancel();
    } catch (_) {}
  }

  String _cleanTextForSpeech(String raw) {
    var text = raw;
    // Remove code blocks
    text = text.replaceAll(RegExp(r'```[\s\S]*?```'), '');
    // Remove inline code
    text = text.replaceAll(RegExp(r'`([^`]+)`'), r'$1');
    // Remove URLs
    text = text.replaceAll(RegExp(r'https?:\/\/\S+'), '');
    // Remove markdown links [text](url) -> text
    text = text.replaceAll(RegExp(r'\[([^\]]+)\]\([^\)]+\)'), r'$1');
    // Remove markdown asterisks, hashes, underscores
    text = text.replaceAll(RegExp(r'[*#_~>]'), '');
    // Replace multiple newlines or spaces with single space
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }
}
