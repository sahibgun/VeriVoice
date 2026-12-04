class VoicePlatformBridge {
  bool get isSupported => false;

  Future<bool> startListening({
    required void Function(String partialTranscript) onTranscript,
    required void Function(String error) onError,
  }) async {
    return false;
  }

  Future<void> stopListening() async {}

  Future<void> speak(String text, {void Function()? onDone}) async {
    onDone?.call();
  }

  Future<void> stopSpeaking() async {}
}
