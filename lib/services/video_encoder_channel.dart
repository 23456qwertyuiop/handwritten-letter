import 'package:flutter/services.dart';

/// Platform channel contract for native H.264 MP4 encoding (+ optional WAV audio muxing)
/// on iOS & Android.
///
/// Channel name: `com.handwrittenletter/video_encoder`
/// Methods:
/// - `start({width, height, fps, outputPath, audioPath?})` -> void
/// - `appendFrame({rgba: Uint8List, frameIndex: int})` -> void
/// - `finish()` -> String (outputPath)
/// - `cancel()` -> void
abstract interface class VideoFrameEncoder {
  Future<void> start({
    required int width,
    required int height,
    required int fps,
    required String outputPath,
    String? audioPath,
  });

  Future<void> appendFrame({
    required Uint8List rgba,
    required int frameIndex,
  });

  Future<String> finish();

  Future<void> cancel();
}

class NativeVideoEncoderChannel implements VideoFrameEncoder {
  const NativeVideoEncoderChannel();

  static const MethodChannel _channel =
      MethodChannel('com.handwrittenletter/video_encoder');

  @override
  Future<void> start({
    required int width,
    required int height,
    required int fps,
    required String outputPath,
    String? audioPath,
  }) async {
    await _channel.invokeMethod<void>('start', <String, dynamic>{
      'width': width,
      'height': height,
      'fps': fps,
      'outputPath': outputPath,
      if (audioPath != null && audioPath.isNotEmpty) 'audioPath': audioPath,
    });
  }

  @override
  Future<void> appendFrame({
    required Uint8List rgba,
    required int frameIndex,
  }) async {
    await _channel.invokeMethod<void>('appendFrame', <String, dynamic>{
      'rgba': rgba,
      'frameIndex': frameIndex,
    });
  }

  @override
  Future<String> finish() async {
    final String? result = await _channel.invokeMethod<String>('finish');
    if (result == null || result.isEmpty) {
      throw StateError('Native encoder returned empty output path.');
    }
    return result;
  }

  @override
  Future<void> cancel() async {
    await _channel.invokeMethod<void>('cancel');
  }
}
