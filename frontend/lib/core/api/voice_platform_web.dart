import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

class VoicePlatformBridge {
  JSObject? _recognition;

  bool get isSupported => true;

  Future<bool> startListening({
    required void Function(String partialTranscript) onTranscript,
    required void Function(String error) onError,
  }) async {
    try {
      final win = web.window as JSObject;
      final ctor = win.getProperty('SpeechRecognition'.toJS) ??
          win.getProperty('webkitSpeechRecognition'.toJS);
      if (ctor == null || ctor.isUndefinedOrNull) {
        return false;
      }

      final rec = (ctor as JSFunction).callAsConstructor<JSObject>();
      rec.setProperty('continuous'.toJS, true.toJS);
      rec.setProperty('interimResults'.toJS, true.toJS);
      rec.setProperty('lang'.toJS, 'en-US'.toJS);

      rec.setProperty(
        'onresult'.toJS,
        ((JSObject event) {
          final results = event.getProperty('results'.toJS) as JSObject?;
          if (results == null) return;
          final len = (results.getProperty('length'.toJS) as JSNumber).toDartInt;
          final buffer = StringBuffer();
          for (var i = 0; i < len; i++) {
            final item = results.getProperty(i.toString().toJS) as JSObject?;
            final alt = item?.getProperty('0'.toJS) as JSObject?;
            final t = alt?.getProperty('transcript'.toJS) as JSString?;
            if (t != null) {
              if (buffer.isNotEmpty) buffer.write(' ');
              buffer.write(t.toDart);
            }
          }
          final text = buffer.toString().trim();
          if (text.isNotEmpty) {
            onTranscript(text);
          }
        }).toJS,
      );

      rec.setProperty(
        'onerror'.toJS,
        ((JSObject event) {
          final err = event.getProperty('error'.toJS) as JSString?;
          onError(err?.toDart ?? 'Microphone recognition unavailable');
        }).toJS,
      );

      rec.callMethod('start'.toJS);
      _recognition = rec;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopListening() async {
    try {
      _recognition?.callMethod('stop'.toJS);
    } catch (_) {}
    _recognition = null;
  }

  Future<void> speak(String text, {void Function()? onDone}) async {
    try {
      final synth = web.window.speechSynthesis;
      synth.cancel();
      final utterance = web.SpeechSynthesisUtterance(text);
      utterance.rate = 1.04;
      utterance.onend = ((web.Event _) {
        onDone?.call();
      }).toJS;
      synth.speak(utterance);
    } catch (_) {
      onDone?.call();
    }
  }

  Future<void> stopSpeaking() async {
    try {
      web.window.speechSynthesis.cancel();
    } catch (_) {}
  }
}
