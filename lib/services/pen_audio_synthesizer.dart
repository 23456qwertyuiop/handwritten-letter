import 'dart:math' as math;
import 'dart:typed_data';

import 'package:handwritten_letter/engine/paper_layout_engine.dart';

/// Pure-Dart synthesizer that generates a subtle, realistic paper-scratching
/// fountain pen WAV track synchronized with a [PlaybackTimeline].
abstract final class PenAudioSynthesizer {
  static const int sampleRate = 44100;
  static const int channels = 1;
  static const int bitsPerSample = 16;

  /// Generates a complete RIFF WAVE (16-bit mono PCM 44.1kHz) byte buffer.
  static Uint8List synthesizeWav(PlaybackTimeline timeline) {
    final int totalSamples =
        math.max(sampleRate ~/ 2, (timeline.totalDurationSec * sampleRate).ceil());
    final Float64List mix = Float64List(totalSamples);

    // Deterministic pseudo-random generator for reproducible paper grain noise.
    int seed = 0x5EED1234;
    double nextNoise() {
      seed = (seed * 1664525 + 1013904223) & 0x7FFFFFFF;
      return (seed / 0x3FFFFFFF) - 1.0;
    }

    // Band-limited paper friction filter states.
    double lp = 0.0;
    double prevLp = 0.0;

    // 1. Synthesize soft pen-on-paper friction during active stroke intervals.
    for (final TimedStrokeInterval seg in timeline.intervals) {
      final int startIdx = (seg.startSec * sampleRate).floor().clamp(0, totalSamples - 1);
      final int endIdx = (seg.endSec * sampleRate).ceil().clamp(startIdx, totalSamples);
      final int len = endIdx - startIdx;
      if (len <= 0) continue;

      final double baseGain = 0.055 + 0.085 * seg.speedFactor;
      final int fade = math.min(len ~/ 3, 180);

      for (int i = 0; i < len; i++) {
        final double n = nextNoise();
        // Low-pass then gentle high-pass -> crisp, soft fibrous paper rustle.
        lp = lp * 0.72 + n * 0.28;
        final double grain = lp - prevLp * 0.62;
        prevLp = lp;

        double env = 1.0;
        if (fade > 0) {
          if (i < fade) {
            env = i / fade;
          } else if (i > len - fade) {
            env = (len - i) / fade;
          }
        }
        mix[startIdx + i] += grain * baseGain * env;
      }
    }

    // 2. Synthesize subtle soft "thump" when the cinnabar seal stamps down.
    if (timeline.sealEndSec > timeline.sealStartSec) {
      final double hitTime =
          timeline.sealStartSec + (timeline.sealEndSec - timeline.sealStartSec) * 0.55;
      final int hitStart = (hitTime * sampleRate).floor().clamp(0, totalSamples - 1);
      final int thumpLen = math.min(sampleRate ~/ 10, totalSamples - hitStart);
      for (int i = 0; i < thumpLen; i++) {
        final double t = i / sampleRate;
        final double env = math.exp(-t * 48.0);
        final double tone = math.sin(2 * math.pi * 115.0 * t);
        final double paperTap = nextNoise() * 0.25 * math.exp(-t * 120.0);
        mix[hitStart + i] += (tone * 0.16 + paperTap) * env;
      }
    }

    return _encodePcm16Wav(mix);
  }

  static Uint8List _encodePcm16Wav(Float64List samples) {
    final int dataBytes = samples.length * 2;
    final ByteData buffer = ByteData(44 + dataBytes);

    void writeAscii(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        buffer.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataBytes, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM chunk size
    buffer.setUint16(20, 1, Endian.little); // PCM format
    buffer.setUint16(22, channels, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * channels * (bitsPerSample ~/ 8), Endian.little);
    buffer.setUint16(32, channels * (bitsPerSample ~/ 8), Endian.little);
    buffer.setUint16(34, bitsPerSample, Endian.little);
    writeAscii(36, 'data');
    buffer.setUint32(40, dataBytes, Endian.little);

    int offset = 44;
    for (int i = 0; i < samples.length; i++) {
      final int pcm = (samples[i].clamp(-0.95, 0.95) * 32767.0).round();
      buffer.setInt16(offset, pcm, Endian.little);
      offset += 2;
    }

    return buffer.buffer.asUint8List();
  }
}
