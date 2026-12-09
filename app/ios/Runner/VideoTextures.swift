import Accelerate
import CoreVideo
import Foundation

#if os(iOS)
  import Flutter
#else
  import FlutterMacOS
#endif

/// Video in calls ("miscord/video"), as the Linux and Windows runners do
/// it (linux/runner/video_texture.cc): a Flutter texture per video, which
/// the core draws a camera or screen into through its view
/// (core/crates/miscord-bridge/src/video.rs). The core hands over RGBA;
/// Flutter takes BGRA pixel buffers.
///
/// Shared with the macOS runner, so it builds against either engine.
final class MiscordVideo: NSObject, FlutterPlugin {
  /// The one there is, for frames from the core's threads to find.
  fileprivate static var shared: MiscordVideo?

  private let textures: FlutterTextureRegistry
  /// Textures by our key for them, on the main thread only. The key, not a
  /// pointer, is what the core hands back when a frame is ready.
  private var byKey: [Int64: (id: Int64, texture: MiscordVideoTexture)] = [:]
  private var nextKey: Int64 = 0

  /// Keys told of a frame and not yet marked, from the core's threads.
  private let pendingLock = NSLock()
  private var pending = Set<Int64>()

  private init(textures: FlutterTextureRegistry) {
    self.textures = textures
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
      let plugin = MiscordVideo(textures: registrar.textures())
      let messenger = registrar.messenger()
    #else
      let plugin = MiscordVideo(textures: registrar.textures)
      let messenger = registrar.messenger
    #endif
    shared = plugin
    let channel = FlutterMethodChannel(name: "miscord/video", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(plugin, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let bridge = videoBridge else {
      return result(FlutterError(code: "unavailable", message: "Miscord's library has no video", details: nil))
    }
    switch call.method {
    case "create":
      // Dart shows video on the core's view, and disposes of it by our key.
      nextKey += 1
      let key = nextKey
      let view = bridge.new(frameReady, UnsafeMutableRawPointer(bitPattern: Int(key)))
      let texture = MiscordVideoTexture(view: view)
      let id = textures.register(texture)
      byKey[key] = (id, texture)
      result(["texture": id, "view": Int64(bitPattern: view), "key": key])
    case "dispose":
      if let key = (call.arguments as? NSNumber)?.int64Value, let found = byKey.removeValue(forKey: key) {
        textures.unregisterTexture(found.id)
        found.texture.free()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// From whichever thread decoded the frame: marked on the main thread,
  /// once however many come before it gets there.
  fileprivate func ready(_ key: Int64) {
    pendingLock.lock()
    let first = pending.insert(key).inserted
    pendingLock.unlock()
    guard first else { return }
    DispatchQueue.main.async { [self] in
      pendingLock.lock()
      pending.remove(key)
      pendingLock.unlock()
      // Gone meanwhile: nothing to mark.
      if let found = byKey[key] {
        textures.textureFrameAvailable(found.id)
      }
    }
  }
}

/// What the core calls when a view has a frame waiting: only the key
/// crosses threads, so a frame that lands as its texture goes finds nothing.
private let frameReady: @convention(c) (UnsafeMutableRawPointer?) -> Void = { data in
  MiscordVideo.shared?.ready(Int64(Int(bitPattern: data)))
}

/// One video: the newest frame of the core's view, turned BGRA.
final class MiscordVideoTexture: NSObject, FlutterTexture {
  private let lock = NSLock()
  private var view: UInt64
  private var pool: CVPixelBufferPool?
  private var poolSize = (width: 0, height: 0)

  init(view: UInt64) {
    self.view = view
  }

  /// The texture is gone: the core stops drawing into it.
  func free() {
    lock.lock()
    defer { lock.unlock() }
    if view != 0 { videoBridge?.free(view) }
    view = 0
  }

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    lock.lock()
    defer { lock.unlock() }
    guard view != 0, let bridge = videoBridge else { return nil }
    var rgba: UnsafePointer<UInt8>?
    var width: UInt32 = 0
    var height: UInt32 = 0
    guard bridge.frame(view, &rgba, &width, &height), let rgba, width > 0, height > 0 else { return nil }
    guard let buffer = makeBuffer(width: Int(width), height: Int(height)) else { return nil }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    var source = vImage_Buffer(
      data: UnsafeMutableRawPointer(mutating: rgba), height: vImagePixelCount(height),
      width: vImagePixelCount(width), rowBytes: Int(width) * 4)
    var destination = vImage_Buffer(
      data: base, height: vImagePixelCount(height), width: vImagePixelCount(width),
      rowBytes: CVPixelBufferGetBytesPerRow(buffer))
    // RGBA to BGRA.
    let order: [UInt8] = [2, 1, 0, 3]
    vImagePermuteChannels_ARGB8888(&source, &destination, order, vImage_Flags(kvImageNoFlags))
    return Unmanaged.passRetained(buffer)
  }

  /// A buffer from a pool kept for the frames' size, new when it changes.
  private func makeBuffer(width: Int, height: Int) -> CVPixelBuffer? {
    if pool == nil || poolSize.width != width || poolSize.height != height {
      let attributes: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferMetalCompatibilityKey as String: true,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
      ]
      pool = nil
      CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
      poolSize = (width, height)
    }
    guard let pool else { return nil }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
    return buffer
  }
}

/// The core's side: the C functions in core/crates/miscord-bridge/src/video.rs,
/// found in the library already loaded for Dart.
private struct VideoBridge {
  typealias Ready = @convention(c) (UnsafeMutableRawPointer?) -> Void
  let new: @convention(c) (Ready, UnsafeMutableRawPointer?) -> UInt64
  let frame:
    @convention(c) (
      UInt64, UnsafeMutablePointer<UnsafePointer<UInt8>?>, UnsafeMutablePointer<UInt32>,
      UnsafeMutablePointer<UInt32>
    ) -> Bool
  let free: @convention(c) (UInt64) -> Void
}

private let videoBridge: VideoBridge? = {
  // RTLD_DEFAULT: every image loaded, the framework the core's built into among them.
  let everywhere = UnsafeMutableRawPointer(bitPattern: -2)
  guard let new = dlsym(everywhere, "miscord_video_view_new"),
    let frame = dlsym(everywhere, "miscord_video_view_frame"),
    let free = dlsym(everywhere, "miscord_video_view_free")
  else {
    NSLog("Miscord: video: the core's video functions aren't loaded")
    return nil
  }
  return VideoBridge(
    new: unsafeBitCast(new, to: (@convention(c) (VideoBridge.Ready, UnsafeMutableRawPointer?) -> UInt64).self),
    frame: unsafeBitCast(
      frame,
      to: (@convention(c) (
        UInt64, UnsafeMutablePointer<UnsafePointer<UInt8>?>, UnsafeMutablePointer<UInt32>,
        UnsafeMutablePointer<UInt32>
      ) -> Bool).self),
    free: unsafeBitCast(free, to: (@convention(c) (UInt64) -> Void).self))
}()
