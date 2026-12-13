// VeriVoice Assisted Live Audio Engine (Web Audio API Bridge)
// Provides 16kHz 16-bit PCM microphone capture and seamless 24kHz PCM scheduled playback with instant barge-in.

(function () {
  const AudioContextClass = window.AudioContext || window.webkitAudioContext;

  class LiveAudioManager {
    constructor() {
      this.playbackContext = null;
      this.captureContext = null;
      this.mediaStream = null;
      this.processorNode = null;
      this.sourceNode = null;
      this.activeSources = new Set();
      this.nextPlayTime = 0;
      this.isCapturing = false;
      this.isAudioSpeaking = false;
      this.onSpeakingStateChange = null;
    }

    unlock() {
      try {
        if (!this.playbackContext || this.playbackContext.state === 'closed') {
          this.playbackContext = new AudioContextClass();
        }
        if (this.playbackContext.state === 'suspended') {
          this.playbackContext.resume();
        }
      } catch (e) {
        console.warn('[VeriVoiceLiveAudio] Unlock error:', e);
      }
    }

    async startCapture(onChunkCallback, onErrorCallback) {
      this.unlock();
      this.stopCapture();

      try {
        const stream = await navigator.mediaDevices.getUserMedia({
          audio: {
            channelCount: 1,
            sampleRate: 16000,
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          },
        });
        this.mediaStream = stream;

        // Try creating 16kHz context if browser supports it
        try {
          this.captureContext = new AudioContextClass({ sampleRate: 16000 });
        } catch (_) {
          this.captureContext = new AudioContextClass();
        }

        if (this.captureContext.state === 'suspended') {
          await this.captureContext.resume();
        }

        const inputSampleRate = this.captureContext.sampleRate;
        this.sourceNode = this.captureContext.createMediaStreamSource(stream);

        // Buffer size 4096 gives ~256ms chunk at 16kHz, low overhead and rock solid
        this.processorNode = this.captureContext.createScriptProcessor(4096, 1, 1);

        this.processorNode.onaudioprocess = (e) => {
          if (!this.isCapturing) return;
          const inputData = e.inputBuffer.getChannelData(0);
          
          let samples16k;
          if (inputSampleRate === 16000) {
            samples16k = inputData;
          } else {
            samples16k = this._downsampleBuffer(inputData, inputSampleRate, 16000);
          }

          const int16 = new Int16Array(samples16k.length);
          for (let i = 0; i < samples16k.length; i++) {
            const s = Math.max(-1, Math.min(1, samples16k[i]));
            int16[i] = s < 0 ? s * 0x8000 : s * 0x7fff;
          }

          const base64Chunk = this._arrayBufferToBase64(int16.buffer);
          if (typeof onChunkCallback === 'function') {
            onChunkCallback(base64Chunk);
          }
        };

        this.sourceNode.connect(this.processorNode);
        this.processorNode.connect(this.captureContext.destination);
        this.isCapturing = true;
        return true;
      } catch (err) {
        console.error('[VeriVoiceLiveAudio] startCapture failed:', err);
        if (typeof onErrorCallback === 'function') {
          onErrorCallback(err.message || 'Microphone access failed');
        }
        return false;
      }
    }

    stopCapture() {
      this.isCapturing = false;
      if (this.processorNode) {
        try {
          this.processorNode.disconnect();
        } catch (_) {}
        this.processorNode = null;
      }
      if (this.sourceNode) {
        try {
          this.sourceNode.disconnect();
        } catch (_) {}
        this.sourceNode = null;
      }
      if (this.mediaStream) {
        try {
          this.mediaStream.getTracks().forEach((track) => track.stop());
        } catch (_) {}
        this.mediaStream = null;
      }
      if (this.captureContext && this.captureContext.state !== 'closed') {
        try {
          this.captureContext.close();
        } catch (_) {}
        this.captureContext = null;
      }
    }

    queuePlaybackChunk(base64Pcm24k) {
      if (!base64Pcm24k) return;
      this.unlock();

      try {
        const floatSamples = this._base64ToFloat32Array(base64Pcm24k);
        if (floatSamples.length === 0) return;

        const ctx = this.playbackContext;
        const buffer = ctx.createBuffer(1, floatSamples.length, 24000);
        buffer.getChannelData(0).set(floatSamples);

        const source = ctx.createBufferSource();
        source.buffer = buffer;
        source.connect(ctx.destination);

        const currentTime = ctx.currentTime;
        if (this.nextPlayTime < currentTime) {
          this.nextPlayTime = currentTime;
        }

        source.start(this.nextPlayTime);
        this.nextPlayTime += buffer.duration;

        this.activeSources.add(source);
        this._updateSpeakingState(true);

        source.onended = () => {
          this.activeSources.delete(source);
          if (this.activeSources.size === 0) {
            this._updateSpeakingState(false);
          }
        };
      } catch (err) {
        console.warn('[VeriVoiceLiveAudio] queuePlaybackChunk failed:', err);
      }
    }

    interruptPlayback() {
      for (const source of this.activeSources) {
        try {
          source.stop();
          source.disconnect();
        } catch (_) {}
      }
      this.activeSources.clear();
      this.nextPlayTime = 0;
      this._updateSpeakingState(false);
    }

    _updateSpeakingState(isSpeaking) {
      if (this.isAudioSpeaking !== isSpeaking) {
        this.isAudioSpeaking = isSpeaking;
        if (typeof this.onSpeakingStateChange === 'function') {
          this.onSpeakingStateChange(isSpeaking);
        }
      }
    }

    _downsampleBuffer(buffer, inputRate, outputRate) {
      if (inputRate === outputRate) return buffer;
      const ratio = inputRate / outputRate;
      const newLength = Math.round(buffer.length / ratio);
      const result = new Float32Array(newLength);
      let offsetResult = 0;
      let offsetBuffer = 0;
      while (offsetResult < result.length) {
        const nextOffsetBuffer = Math.round((offsetResult + 1) * ratio);
        let accum = 0;
        let count = 0;
        for (let i = offsetBuffer; i < nextOffsetBuffer && i < buffer.length; i++) {
          accum += buffer[i];
          count++;
        }
        result[offsetResult] = count > 0 ? accum / count : 0;
        offsetResult++;
        offsetBuffer = nextOffsetBuffer;
      }
      return result;
    }

    _arrayBufferToBase64(buffer) {
      let binary = '';
      const bytes = new Uint8Array(buffer);
      const len = bytes.byteLength;
      for (let i = 0; i < len; i++) {
        binary += String.fromCharCode(bytes[i]);
      }
      return window.btoa(binary);
    }

    _base64ToFloat32Array(base64) {
      const binaryString = window.atob(base64);
      const len = binaryString.length;
      const bytes = new Uint8Array(len);
      for (let i = 0; i < len; i++) {
        bytes[i] = binaryString.charCodeAt(i);
      }
      const int16Array = new Int16Array(bytes.buffer, bytes.byteOffset, Math.floor(bytes.byteLength / 2));
      const float32Array = new Float32Array(int16Array.length);
      for (let i = 0; i < int16Array.length; i++) {
        float32Array[i] = int16Array[i] / 32768.0;
      }
      return float32Array;
    }
  }

  window.VeriVoiceLiveAudio = new LiveAudioManager();
})();
