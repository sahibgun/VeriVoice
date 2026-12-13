// VeriVoice Assisted Live Audio Engine (Web Audio API Bridge)
// Provides 16kHz 16-bit PCM microphone capture via AudioWorklet (inline Blob) with live RMS volume meter
// and seamless 24kHz PCM scheduled playback with instant barge-in.

(function () {
  const AudioContextClass = window.AudioContext || window.webkitAudioContext;

  class LiveAudioManager {
    constructor() {
      this.playbackContext = null;
      this.captureContext = null;
      this.mediaStream = null;
      this.workletNode = null;
      this.processorNode = null;
      this.sourceNode = null;
      this.zeroGainNode = null;
      this.activeSources = new Set();
      this.nextPlayTime = 0;
      this.isCapturing = false;
      this.isAudioSpeaking = false;
      this.onSpeakingStateChange = null;
      this.pcmAccumulator = [];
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

    async startCapture(onChunkCallback, onErrorCallback, onLevelCallback) {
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

        // Try creating 16kHz context if browser supports custom sample rates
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

        // Zero-gain routing: keeps Chrome audio graph clock pumping without speaker echo
        const zeroGain = this.captureContext.createGain();
        zeroGain.gain.value = 0.0;
        this.zeroGainNode = zeroGain;
        zeroGain.connect(this.captureContext.destination);

        this.pcmAccumulator = [];

        const handlePcmFloats = (floatData) => {
          if (!this.isCapturing) return;

          // Compute RMS volume level for live visualizer
          let sumSquares = 0;
          for (let i = 0; i < floatData.length; i++) {
            sumSquares += floatData[i] * floatData[i];
          }
          const rms = Math.sqrt(sumSquares / floatData.length);
          const normalizedLevel = Math.min(1.0, Math.max(0.0, rms * 4.5));
          if (typeof onLevelCallback === 'function') {
            onLevelCallback(normalizedLevel);
          }

          // Downsample to 16kHz if needed
          let samples16k;
          if (inputSampleRate === 16000) {
            samples16k = floatData;
          } else {
            samples16k = this._downsampleBuffer(floatData, inputSampleRate, 16000);
          }

          // Quantize to 16-bit signed PCM and accumulate into 100ms chunks
          for (let i = 0; i < samples16k.length; i++) {
            const s = Math.max(-1, Math.min(1, samples16k[i]));
            this.pcmAccumulator.push(s < 0 ? s * 0x8000 : s * 0x7fff);
          }

          // 100ms chunk at 16,000 Hz = exactly 1,600 samples (3,200 bytes)
          const CHUNK_SIZE = 1600;
          while (this.pcmAccumulator.length >= CHUNK_SIZE) {
            const chunkSamples = this.pcmAccumulator.splice(0, CHUNK_SIZE);
            const int16 = new Int16Array(chunkSamples);
            const base64Chunk = this._arrayBufferToBase64(int16.buffer);
            if (typeof onChunkCallback === 'function') {
              onChunkCallback(base64Chunk);
            }
          }
        };

        // Try AudioWorklet via inline Blob URL
        let workletLoaded = false;
        if (this.captureContext.audioWorklet && typeof this.captureContext.audioWorklet.addModule === 'function') {
          try {
            const workletCode = `
              class LiveAudioRecorderProcessor extends AudioWorkletProcessor {
                constructor() {
                  super();
                  this.bufferSize = 2048;
                  this.buffer = new Float32Array(this.bufferSize);
                  this.bufferIndex = 0;
                }

                process(inputs) {
                  const input = inputs[0];
                  if (input && input[0]) {
                    const channel = input[0];
                    for (let i = 0; i < channel.length; i++) {
                      this.buffer[this.bufferIndex++] = channel[i];
                      if (this.bufferIndex >= this.bufferSize) {
                        this.port.postMessage(this.buffer.slice(0, this.bufferSize));
                        this.bufferIndex = 0;
                      }
                    }
                  }
                  return true;
                }
              }
              registerProcessor('live-audio-recorder-processor', LiveAudioRecorderProcessor);
            `;
            const blob = new Blob([workletCode], { type: 'application/javascript' });
            const blobUrl = URL.createObjectURL(blob);
            await this.captureContext.audioWorklet.addModule(blobUrl);
            URL.revokeObjectURL(blobUrl);

            this.workletNode = new AudioWorkletNode(this.captureContext, 'live-audio-recorder-processor');
            this.workletNode.port.onmessage = (event) => {
              handlePcmFloats(event.data);
            };

            this.sourceNode.connect(this.workletNode);
            this.workletNode.connect(this.zeroGainNode);
            workletLoaded = true;
            console.log('[VeriVoiceLiveAudio] AudioWorklet initialized with zeroGain routing.');
          } catch (workletErr) {
            console.warn('[VeriVoiceLiveAudio] AudioWorklet fallback to ScriptProcessor:', workletErr);
          }
        }

        // Fallback to ScriptProcessor if AudioWorklet unavailable or failed
        if (!workletLoaded) {
          this.processorNode = this.captureContext.createScriptProcessor(2048, 1, 1);
          this.processorNode.onaudioprocess = (e) => {
            const inputData = e.inputBuffer.getChannelData(0);
            handlePcmFloats(inputData);
          };
          this.sourceNode.connect(this.processorNode);
          this.processorNode.connect(this.zeroGainNode);
          console.log('[VeriVoiceLiveAudio] ScriptProcessor initialized with zeroGain routing.');
        }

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
      this.pcmAccumulator = [];
      if (this.zeroGainNode) {
        try {
          this.zeroGainNode.disconnect();
        } catch (_) {}
        this.zeroGainNode = null;
      }
      if (this.workletNode) {
        try {
          this.workletNode.disconnect();
        } catch (_) {}
        this.workletNode = null;
      }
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
