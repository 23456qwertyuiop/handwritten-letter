import AVFoundation
import CoreVideo
import Flutter
import Foundation
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    VideoEncoderPlugin.register(with: engineBridge.applicationRegistrar.messenger())
  }
}

/// Native iOS H.264 MP4 encoder backed by AVAssetWriter + optional WAV audio muxing.
final class VideoEncoderPlugin {
  static let channelName = "com.handwrittenletter/video_encoder"

  private let queue = DispatchQueue(label: "com.handwrittenletter.video_encoder")
  private var writer: AVAssetWriter?
  private var writerInput: AVAssetWriterInput?
  private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var width: Int = 0
  private var height: Int = 0
  private var fps: Int32 = 30
  private var finalOutputURL: URL?
  private var videoOutputURL: URL?
  private var audioURL: URL?

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    let instance = VideoEncoderPlugin()
    channel.setMethodCallHandler { call, result in
      instance.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      guard let args = call.arguments as? [String: Any],
            let width = args["width"] as? Int,
            let height = args["height"] as? Int,
            let fps = args["fps"] as? Int,
            let outputPath = args["outputPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing start arguments", details: nil))
        return
      }
      let audioPath = args["audioPath"] as? String
      queue.async {
        self.startEncoder(
          width: width,
          height: height,
          fps: Int32(fps),
          outputPath: outputPath,
          audioPath: audioPath,
          result: result
        )
      }

    case "appendFrame":
      guard let args = call.arguments as? [String: Any],
            let data = args["rgba"] as? FlutterStandardTypedData,
            let frameIndex = args["frameIndex"] as? Int else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing frame arguments", details: nil))
        return
      }
      queue.async {
        self.appendFrame(rgba: data.data, frameIndex: frameIndex, result: result)
      }

    case "finish":
      queue.async {
        self.finishEncoder(result: result)
      }

    case "cancel":
      queue.async {
        self.cancelEncoder()
        DispatchQueue.main.async { result(nil) }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startEncoder(
    width: Int,
    height: Int,
    fps: Int32,
    outputPath: String,
    audioPath: String?,
    result: @escaping FlutterResult
  ) {
    cancelEncoder()
    let finalURL = URL(fileURLWithPath: outputPath)
    let hasAudio = audioPath != nil && FileManager.default.fileExists(atPath: audioPath!)
    let targetVideoURL = hasAudio
      ? URL(fileURLWithPath: outputPath + ".video.mp4")
      : finalURL

    if FileManager.default.fileExists(atPath: finalURL.path) {
      try? FileManager.default.removeItem(at: finalURL)
    }
    if FileManager.default.fileExists(atPath: targetVideoURL.path) {
      try? FileManager.default.removeItem(at: targetVideoURL)
    }

    do {
      let writer = try AVAssetWriter(outputURL: targetVideoURL, fileType: .mp4)
      let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: width * height * 6,
          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        ],
      ]
      let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
      input.expectsMediaDataInRealTime = false

      let pixelBufferAttrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
      ]
      let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: pixelBufferAttrs
      )

      guard writer.canAdd(input) else {
        DispatchQueue.main.async {
          result(FlutterError(code: "ENCODER_INIT", message: "Cannot add video input", details: nil))
        }
        return
      }

      writer.add(input)
      guard writer.startWriting() else {
        let msg = writer.error?.localizedDescription ?? "startWriting failed"
        DispatchQueue.main.async {
          result(FlutterError(code: "ENCODER_START", message: msg, details: nil))
        }
        return
      }
      writer.startSession(atSourceTime: .zero)

      self.writer = writer
      self.writerInput = input
      self.adaptor = adaptor
      self.width = width
      self.height = height
      self.fps = fps
      self.finalOutputURL = finalURL
      self.videoOutputURL = targetVideoURL
      self.audioURL = hasAudio ? URL(fileURLWithPath: audioPath!) : nil

      DispatchQueue.main.async { result(nil) }
    } catch {
      DispatchQueue.main.async {
        result(FlutterError(code: "ENCODER_ERROR", message: error.localizedDescription, details: nil))
      }
    }
  }

  private func appendFrame(rgba: Data, frameIndex: Int, result: @escaping FlutterResult) {
    guard let input = writerInput, let adaptor = adaptor else {
      DispatchQueue.main.async {
        result(FlutterError(code: "NOT_STARTED", message: "Encoder not started", details: nil))
      }
      return
    }

    let expectedCount = width * height * 4
    guard rgba.count >= expectedCount else {
      DispatchQueue.main.async {
        result(FlutterError(code: "BAD_FRAME", message: "Frame buffer size mismatch", details: nil))
      }
      return
    }

    while !input.isReadyForMoreMediaData {
      Thread.sleep(forTimeInterval: 0.005)
    }

    var pixelBuffer: CVPixelBuffer?
    let status: CVReturn
    if let pool = adaptor.pixelBufferPool {
      status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
    } else {
      status = CVPixelBufferCreate(
        kCFAllocatorDefault,
        width,
        height,
        kCVPixelFormatType_32BGRA,
        nil,
        &pixelBuffer
      )
    }

    guard status == kCVReturnSuccess, let buffer = pixelBuffer else {
      DispatchQueue.main.async {
        result(FlutterError(code: "PIXEL_BUFFER", message: "Failed to allocate pixel buffer", details: nil))
      }
      return
    }

    CVPixelBufferLockBaseAddress(buffer, [])
    if let baseAddr = CVPixelBufferGetBaseAddress(buffer) {
      let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
      let dst = baseAddr.assumingMemoryBound(to: UInt8.self)
      rgba.withUnsafeBytes { rawBuf in
        guard let src = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
        for y in 0..<height {
          let srcRow = y * width * 4
          let dstRow = y * bytesPerRow
          for x in 0..<width {
            let s = srcRow + x * 4
            let d = dstRow + x * 4
            dst[d] = src[s + 2]
            dst[d + 1] = src[s + 1]
            dst[d + 2] = src[s]
            dst[d + 3] = src[s + 3]
          }
        }
      }
    }
    CVPixelBufferUnlockBaseAddress(buffer, [])

    let pts = CMTime(value: CMTimeValue(frameIndex), timescale: fps)
    let ok = adaptor.append(buffer, withPresentationTime: pts)
    if !ok {
      let msg = writer?.error?.localizedDescription ?? "Failed to append frame"
      DispatchQueue.main.async {
        result(FlutterError(code: "APPEND_FAILED", message: msg, details: nil))
      }
      return
    }

    DispatchQueue.main.async { result(nil) }
  }

  private func finishEncoder(result: @escaping FlutterResult) {
    guard let writer = writer,
          let input = writerInput,
          let finalURL = finalOutputURL,
          let videoURL = videoOutputURL else {
      DispatchQueue.main.async {
        result(FlutterError(code: "NOT_STARTED", message: "Encoder not started", details: nil))
      }
      return
    }

    let pendingAudioURL = audioURL
    input.markAsFinished()
    writer.finishWriting {
      let err = writer.error
      self.writer = nil
      self.writerInput = nil
      self.adaptor = nil
      self.finalOutputURL = nil
      self.videoOutputURL = nil
      self.audioURL = nil

      if let err = err {
        DispatchQueue.main.async {
          result(FlutterError(code: "FINISH_FAILED", message: err.localizedDescription, details: nil))
        }
        return
      }

      if let audioURL = pendingAudioURL, videoURL != finalURL {
        self.muxAudioAndVideo(
          videoURL: videoURL,
          audioURL: audioURL,
          outputURL: finalURL,
          result: result
        )
      } else {
        DispatchQueue.main.async { result(finalURL.path) }
      }
    }
  }

  private func muxAudioAndVideo(
    videoURL: URL,
    audioURL: URL,
    outputURL: URL,
    result: @escaping FlutterResult
  ) {
    let composition = AVMutableComposition()
    let videoAsset = AVURLAsset(url: videoURL)
    let audioAsset = AVURLAsset(url: audioURL)

    guard let srcVideoTrack = videoAsset.tracks(withMediaType: .video).first,
          let dstVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
          ) else {
      fallbackToVideoOnly(videoURL: videoURL, outputURL: outputURL, result: result)
      return
    }

    let videoRange = CMTimeRange(start: .zero, duration: videoAsset.duration)
    do {
      try dstVideoTrack.insertTimeRange(videoRange, of: srcVideoTrack, at: .zero)
      if let srcAudioTrack = audioAsset.tracks(withMediaType: .audio).first,
         let dstAudioTrack = composition.addMutableTrack(
           withMediaType: .audio,
           preferredTrackID: kCMPersistentTrackID_Invalid
         ) {
        let audioDur = CMTimeMinimum(audioAsset.duration, videoAsset.duration)
        let audioRange = CMTimeRange(start: .zero, duration: audioDur)
        try dstAudioTrack.insertTimeRange(audioRange, of: srcAudioTrack, at: .zero)
      }
    } catch {
      fallbackToVideoOnly(videoURL: videoURL, outputURL: outputURL, result: result)
      return
    }

    guard let exportSession = AVAssetExportSession(
      asset: composition,
      presetName: AVAssetExportPresetHighestQuality
    ) else {
      fallbackToVideoOnly(videoURL: videoURL, outputURL: outputURL, result: result)
      return
    }

    exportSession.outputURL = outputURL
    exportSession.outputFileType = .mp4
    exportSession.shouldOptimizeForNetworkUse = true
    exportSession.exportAsynchronously {
      if exportSession.status == .completed {
        try? FileManager.default.removeItem(at: videoURL)
        DispatchQueue.main.async { result(outputURL.path) }
      } else {
        self.fallbackToVideoOnly(videoURL: videoURL, outputURL: outputURL, result: result)
      }
    }
  }

  private func fallbackToVideoOnly(
    videoURL: URL,
    outputURL: URL,
    result: @escaping FlutterResult
  ) {
    try? FileManager.default.removeItem(at: outputURL)
    try? FileManager.default.moveItem(at: videoURL, to: outputURL)
    DispatchQueue.main.async { result(outputURL.path) }
  }

  private func cancelEncoder() {
    writer?.cancelWriting()
    if let vUrl = videoOutputURL, vUrl != finalOutputURL {
      try? FileManager.default.removeItem(at: vUrl)
    }
    writer = nil
    writerInput = nil
    adaptor = nil
    finalOutputURL = nil
    videoOutputURL = nil
    audioURL = nil
  }
}
