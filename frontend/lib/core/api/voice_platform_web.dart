import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

class VoicePlatformBridge {
  JSObject? _recognition;
  JSObject? _audioContext;
  web.HTMLAudioElement? _fallbackAudioElement;
  bool _isListening = false;
  bool _isSpeaking = false;
  bool _audioUnlocked = false;

  bool get isSupported {
    final win = web.window as JSObject;
    final ctor = win.getProperty('SpeechRecognition'.toJS) ??
        win.getProperty('webkitSpeechRecognition'.toJS);
    return ctor != null && !ctor.isUndefinedOrNull;
  }

  bool get isSpeechSynthesisSupported {
    try {
      final win = web.window as JSObject;
      final synth = win.getProperty('speechSynthesis'.toJS);
      return synth != null && !synth.isUndefinedOrNull;
    } catch (_) {
      return false;
    }
  }

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  bool get isAudioUnlocked => _audioUnlocked;

  /// Synchronously unlocks mobile audio & speech synthesis on a direct user gesture
  /// (e.g. click, tap, keydown). Must be invoked synchronously BEFORE any async await.
  /// Solves iOS Safari & Android Chrome autoplay restrictions.
  void unlockAudioContext() {
    try {
      final win = web.window as JSObject;

      // 1. Unlock Web SpeechSynthesis via a synchronous zero-volume utterance
      if (isSpeechSynthesisSupported) {
        final synth = web.window.speechSynthesis;
        synth.cancel(); // Cleans any stale state
        final emptyUtterance = web.SpeechSynthesisUtterance(' ');
        emptyUtterance.volume = 0.0;
        emptyUtterance.rate = 1.0;
        synth.speak(emptyUtterance);
      }

      // 2. Unlock Web Audio Context
      final ctxCtor = win.getProperty('AudioContext'.toJS) ??
          win.getProperty('webkitAudioContext'.toJS);
      if (ctxCtor != null && !ctxCtor.isUndefinedOrNull) {
        _audioContext ??= (ctxCtor as JSFunction).callAsConstructor<JSObject>();
        final state = (_audioContext!.getProperty('state'.toJS) as JSString?)?.toDart;
        if (state == 'suspended') {
          _audioContext!.callMethod('resume'.toJS);
        }
      }

      // 3. Prime reusable HTMLAudioElement for mobile playback fallback
      if (_fallbackAudioElement == null) {
        final audio = web.HTMLAudioElement();
        // Silent 1-sample WAV or empty audio data URI
        audio.src = 'data:audio/wav;base64,UklGRigAAABXQVZFZm10IBIAAAABAAEARKwAAIhYAQACABAAAABkYXRhAgAAAAEA';
        audio.volume = 0.01;
        final playPromise = audio.play();
        if (!playPromise.isUndefinedOrNull) {
          (playPromise as JSObject).callMethod(
            'catch'.toJS,
            ((JSObject _) {}).toJS,
          );
        }
        _fallbackAudioElement = audio;
      }

      // 4. Unlock Live Audio Engine
      final liveAudio = win.getProperty('VeriVoiceLiveAudio'.toJS) as JSObject?;
      if (liveAudio != null && !liveAudio.isUndefinedOrNull) {
        liveAudio.callMethod('unlock'.toJS);
      }

      _audioUnlocked = true;
    } catch (_) {}
  }

  /// Waits asynchronously for voices to be loaded if getVoices() returns empty.
  Future<List<web.SpeechSynthesisVoice>> _getVoicesAsync() async {
    final synth = web.window.speechSynthesis;
    var voices = synth.getVoices();
    if (voices.length > 0) {
      final list = <web.SpeechSynthesisVoice>[];
      for (var i = 0; i < voices.length; i++) {
        list.add(voices[i]);
      }
      return list;
    }

    final completer = Completer<List<web.SpeechSynthesisVoice>>();
    JSFunction? callback;

    void cleanup() {
      if (callback != null) {
        synth.onvoiceschanged = null;
      }
    }

    callback = ((web.Event _) {
      cleanup();
      final fresh = synth.getVoices();
      final list = <web.SpeechSynthesisVoice>[];
      for (var i = 0; i < fresh.length; i++) {
        list.add(fresh[i]);
      }
      if (!completer.isCompleted) completer.complete(list);
    }).toJS;

    synth.onvoiceschanged = callback;

    // Timeout fallback after 350ms so speech is never indefinitely blocked
    Timer(const Duration(milliseconds: 350), () {
      if (!completer.isCompleted) {
        cleanup();
        final fresh = synth.getVoices();
        final list = <web.SpeechSynthesisVoice>[];
        for (var i = 0; i < fresh.length; i++) {
          list.add(fresh[i]);
        }
        completer.complete(list);
      }
    });

    return completer.future;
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
        onError('Voice speech recognition is not supported in this browser. Please use Chrome, Safari or Edge.');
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
      // continuous = false gives clean natural pauses on mobile and desktop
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
              humanMessage = 'Microphone permission denied. Tap the mic icon in your address bar or browser settings to allow access.';
              break;
            case 'no-speech':
              humanMessage = 'No speech detected. Please speak closer to your microphone.';
              break;
            case 'audio-capture':
              humanMessage = 'No working microphone found on your mobile device.';
              break;
            case 'network':
              humanMessage = 'Speech recognition network error. Please verify your connection.';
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
  /// Returns `true` if playback succeeded or `false` if autoplay was blocked by the browser.
  Future<bool> speak(String text, {void Function()? onDone}) async {
    final cleanText = _cleanTextForSpeech(text);
    if (cleanText.trim().isEmpty) {
      onDone?.call();
      return true;
    }

    if (!isSpeechSynthesisSupported) {
      onDone?.call();
      return false;
    }

    try {
      final synth = web.window.speechSynthesis;
      // Do NOT use pause()/resume() on mobile due to Android Chrome freeze bugs; use cancel()
      synth.cancel();

      _isSpeaking = true;
      final utterance = web.SpeechSynthesisUtterance(cleanText);
      utterance.rate = 1.0;
      utterance.pitch = 1.0;
      utterance.volume = 1.0;
      utterance.lang = 'en-US';

      // Asynchronously fetch voices without stalling
      final voices = await _getVoicesAsync();
      if (voices.isNotEmpty) {
        // Priority 1: Match English voices by preferred quality
        web.SpeechSynthesisVoice? matched;
        for (final v in voices) {
          final lang = v.lang.toLowerCase();
          final name = v.name.toLowerCase();
          if (lang.startsWith('en')) {
            if (name.contains('google') ||
                name.contains('natural') ||
                name.contains('samantha') ||
                name.contains('siri') ||
                name.contains('karen') ||
                name.contains('daniel')) {
              matched = v;
              break;
            }
          }
        }
        // Priority 2: Any English voice
        matched ??= voices.where((v) => v.lang.toLowerCase().startsWith('en')).firstOrNull;

        if (matched != null) {
          utterance.voice = matched;
          utterance.lang = matched.lang;
        }
      }

      final completer = Completer<bool>();

      utterance.onend = ((web.Event _) {
        _isSpeaking = false;
        onDone?.call();
        if (!completer.isCompleted) completer.complete(true);
      }).toJS;

      utterance.onerror = ((web.Event event) {
        _isSpeaking = false;
        onDone?.call();
        if (!completer.isCompleted) completer.complete(false);
      }).toJS;

      synth.speak(utterance);
      return await completer.future;
    } catch (e) {
      _isSpeaking = false;
      onDone?.call();
      return false;
    }
  }

  Future<void> stopSpeaking() async {
    _isSpeaking = false;
    try {
      if (isSpeechSynthesisSupported) {
        web.window.speechSynthesis.cancel();
      }
      if (_fallbackAudioElement != null) {
        _fallbackAudioElement!.pause();
        _fallbackAudioElement!.currentTime = 0;
      }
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

  // ==================== ASSISTED GEMINI LIVE METHODS ====================

  /// Starts streaming 16kHz 16-bit PCM microphone chunks for Assisted Live mode.
  Future<bool> startLiveAudioStream({
    required void Function(String base64PcmChunk) onAudioChunk,
    required void Function(String error) onError,
    void Function(double level)? onVolumeLevel,
  }) async {
    unlockAudioContext();
    try {
      final win = web.window as JSObject;
      final liveAudio = win.getProperty('VeriVoiceLiveAudio'.toJS) as JSObject?;
      if (liveAudio == null || liveAudio.isUndefinedOrNull) {
        onError('Live audio engine not initialized');
        return false;
      }

      final onChunkJS = ((JSString chunk) {
        onAudioChunk(chunk.toDart);
      }).toJS;

      final onErrorJS = ((JSString err) {
        onError(err.toDart);
      }).toJS;

      final onLevelJS = ((JSNumber level) {
        onVolumeLevel?.call(level.toDartDouble);
      }).toJS;

      final promise = liveAudio.callMethod<JSPromise<JSBoolean>>(
        'startCapture'.toJS,
        onChunkJS,
        onErrorJS,
        onLevelJS,
      );
      final result = await promise.toDart;
      return result.toDart;
    } catch (e) {
      onError('Microphone capture error: $e');
      return false;
    }
  }

  /// Stops streaming microphone chunks.
  Future<void> stopLiveAudioStream() async {
    try {
      final win = web.window as JSObject;
      final liveAudio = win.getProperty('VeriVoiceLiveAudio'.toJS) as JSObject?;
      if (liveAudio != null && !liveAudio.isUndefinedOrNull) {
        liveAudio.callMethod('stopCapture'.toJS);
      }
    } catch (_) {}
  }

  /// Decodes and schedules incoming 24kHz 16-bit mono PCM chunks from Gemini Live.
  void playLivePcmChunk(String base64Chunk) {
    try {
      final win = web.window as JSObject;
      final liveAudio = win.getProperty('VeriVoiceLiveAudio'.toJS) as JSObject?;
      if (liveAudio != null && !liveAudio.isUndefinedOrNull) {
        liveAudio.callMethod('queuePlaybackChunk'.toJS, base64Chunk.toJS);
      }
    } catch (_) {}
  }

  /// Immediately cuts off scheduled/playing AI audio for instant barge-in.
  void interruptLivePlayback() {
    try {
      final win = web.window as JSObject;
      final liveAudio = win.getProperty('VeriVoiceLiveAudio'.toJS) as JSObject?;
      if (liveAudio != null && !liveAudio.isUndefinedOrNull) {
        liveAudio.callMethod('interruptPlayback'.toJS);
      }
    } catch (_) {}
  }

  /// Subscribes to speaking state updates (true when PCM is playing out of speaker).
  void setLiveSpeakingListener(void Function(bool isSpeaking) onSpeakingStateChange) {
    try {
      final win = web.window as JSObject;
      final liveAudio = win.getProperty('VeriVoiceLiveAudio'.toJS) as JSObject?;
      if (liveAudio != null && !liveAudio.isUndefinedOrNull) {
        final callback = ((JSBoolean speaking) {
          onSpeakingStateChange(speaking.toDart);
        }).toJS;
        liveAudio.setProperty('onSpeakingStateChange'.toJS, callback);
      }
    } catch (_) {}
  }
}
