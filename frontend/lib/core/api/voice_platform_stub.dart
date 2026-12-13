class VoicePlatformBridge {
  bool get isSupported => false;
  bool get isSpeechSynthesisSupported => false;
  bool get isListening => false;
  bool get isSpeaking => false;

  void unlockAudioContext() {}

  Future<bool> startListening({
    required void Function(String liveTranscript, bool isFinal) onTranscript,
    required void Function(String finalTranscript) onFinalTranscript,
    required void Function(String error) onError,
    void Function()? onListeningStarted,
    void Function()? onListeningEnded,
  }) async {
    return false;
  }

  Future<void> stopListening() async {}
  Future<void> abortListening() async {}

  Future<bool> speak(String text, {void Function()? onDone}) async {
    onDone?.call();
    return true;
  }

  Future<void> stopSpeaking() async {}
}
