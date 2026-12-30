import AVFoundation
import AudioToolbox
import Flutter
import ImageIO
import UIKit
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    MiscordPlugin.audioIdle()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MiscordPlugin") {
      MiscordPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MiscordVideo") {
      MiscordVideo.register(with: registrar)
    }
  }
}

/// Miscord's own channels on iOS, the ones the Android app answers too
/// (android/…/MainActivity.kt):
/// - "miscord/auth": the browser finishing sign-in by opening
///   `com.github.superfes.miscord:/callback?…`, handed to Dart, or kept
///   until it asks ("takeRedirect").
/// - "miscord/incoming": `matrix:` links Miscord is opened with, handed to
///   Dart, or kept until it asks ("take").
/// - "miscord/call": the microphone permission, the audio session set for
///   a call while one's on (so it goes on with the screen locked, with the
///   "audio" background mode), and buzzing while a call rings.
/// - "miscord/speech": reading aloud; see [MiscordSpeech].
/// - "miscord/web_cookies": the web view's cookies; see [MiscordWebCookies].
/// - "miscord/pictures": a HEIC (or other picture ImageIO reads that
///   Flutter can't) as a PNG to show ("png"), the right way up, no bigger
///   than asked. The core can't ship HEIC's codec; iOS has one.
class MiscordPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  static let redirectScheme = "com.github.superfes.miscord"

  private var auth: FlutterMethodChannel?
  private var incoming: FlutterMethodChannel?
  /// `matrix:` links that came before Dart asked for them.
  private var pendingLinks: [String] = []
  private var dartTookLinks = false
  /// A sign-in redirect that came before Dart asked for it.
  private var pendingRedirect: String?
  private var dartListening = false
  private var buzzing: Timer?

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = MiscordPlugin()
    let auth = FlutterMethodChannel(name: "miscord/auth", binaryMessenger: registrar.messenger())
    auth.setMethodCallHandler { [weak plugin] call, result in
      guard let plugin else { return result(nil) }
      switch call.method {
      case "takeRedirect":
        plugin.dartListening = true
        result(plugin.pendingRedirect)
        plugin.pendingRedirect = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    plugin.auth = auth
    let incoming = FlutterMethodChannel(name: "miscord/incoming", binaryMessenger: registrar.messenger())
    incoming.setMethodCallHandler { [weak plugin] call, result in
      guard let plugin else { return result(nil) }
      switch call.method {
      case "take":
        plugin.dartTookLinks = true
        result(plugin.pendingLinks.map { ["kind": "link", "value": $0] })
        plugin.pendingLinks.removeAll()
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    plugin.incoming = incoming
    let calls = FlutterMethodChannel(name: "miscord/call", binaryMessenger: registrar.messenger())
    calls.setMethodCallHandler { [weak plugin] call, result in
      guard let plugin else { return result(nil) }
      switch call.method {
      case "askMicrophone":
        plugin.askMicrophone(result)
      case "started":
        MiscordPlugin.audioForCall()
        result(nil)
      case "ended":
        plugin.buzz(false)
        MiscordPlugin.audioIdle(deactivate: true)
        result(nil)
      case "ring":
        plugin.buzz((call.arguments as? Bool) ?? false)
        result(nil)
      case "fullScreenCalls":
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let pictures = FlutterMethodChannel(name: "miscord/pictures", binaryMessenger: registrar.messenger())
    pictures.setMethodCallHandler { call, result in
      guard call.method == "png", let args = call.arguments as? [String: Any],
        let data = args["data"] as? FlutterStandardTypedData
      else { return result(FlutterMethodNotImplemented) }
      let side = (args["maxSide"] as? Int) ?? 4096
      DispatchQueue.global(qos: .userInitiated).async {
        let png = MiscordPlugin.png(data.data, maxSide: side)
        DispatchQueue.main.async { result(png.map { FlutterStandardTypedData(bytes: $0) }) }
      }
    }
    // The icon on the home screen: one of the alternates in Assets.xcassets
    // (AppIcon-<id>), or nil for Miscord's own. iOS says it changed.
    let icon = FlutterMethodChannel(name: "miscord/appIcon", binaryMessenger: registrar.messenger())
    icon.setMethodCallHandler { call, result in
      let app = UIApplication.shared
      switch call.method {
      case "current":
        result(app.alternateIconName.map { String($0.dropFirst("AppIcon-".count)) })
      case "set":
        guard app.supportsAlternateIcons else {
          return result(FlutterError(code: "unsupported", message: "This device can't change the icon", details: nil))
        }
        let id = call.arguments as? String
        app.setAlternateIconName(id.map { "AppIcon-\($0)" }) { error in
          DispatchQueue.main.async {
            if let error {
              result(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
            } else {
              result(nil)
            }
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    MiscordSpeech.register(messenger: registrar.messenger())
    MiscordWebCookies.register(messenger: registrar.messenger())
    registrar.addApplicationDelegate(plugin)
    registrar.addSceneDelegate(plugin)
    registrar.publish(plugin)
  }

  // MARK: Pictures

  /// `data` decoded by ImageIO and drawn upright into a PNG no bigger than
  /// `maxSide`; nil when ImageIO can't read it.
  static func png(_ data: Data, maxSide: Int) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(1, min(maxSide, 4096)),
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
    return UIImage(cgImage: image).pngData()
  }

  // MARK: Sign-in redirects

  private func opened(_ url: URL) -> Bool {
    if url.scheme?.lowercased() == "matrix" {
      if dartTookLinks, let incoming {
        incoming.invokeMethod("link", arguments: url.absoluteString)
      } else {
        pendingLinks.append(url.absoluteString)
      }
      return true
    }
    guard url.scheme == MiscordPlugin.redirectScheme else { return false }
    if dartListening, let auth {
      auth.invokeMethod("redirect", arguments: url.absoluteString)
    } else {
      pendingRedirect = url.absoluteString
    }
    return true
  }

  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    var handled = false
    for context in connectionOptions?.urlContexts ?? [] where opened(context.url) {
      handled = true
    }
    return handled
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    var handled = false
    for context in URLContexts where opened(context.url) {
      handled = true
    }
    return handled
  }

  func application(
    _ application: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    opened(url)
  }

  // MARK: Calls

  private func askMicrophone(_ result: @escaping FlutterResult) {
    let session = AVAudioSession.sharedInstance()
    switch session.recordPermission {
    case .granted:
      result(true)
    case .denied:
      result(false)
    default:
      session.requestRecordPermission { granted in
        DispatchQueue.main.async { result(granted) }
      }
    }
  }

  /// Out loud and recording, without stopping other apps' sound: voice
  /// messages, and videos through the speaker rather than the earpiece.
  static func audioIdle(deactivate: Bool = false) {
    let session = AVAudioSession.sharedInstance()
    do {
      if deactivate {
        try session.setActive(false, options: .notifyOthersOnDeactivation)
      }
      try session.setCategory(
        .playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers])
    } catch {
      NSLog("Miscord: audio session: \(error)")
    }
  }

  /// A call: voice chat, Bluetooth headsets' microphones, and other apps'
  /// sound stopped while it's on.
  static func audioForCall() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
      try session.setActive(true)
    } catch {
      NSLog("Miscord: call audio session: \(error)")
    }
  }

  /// Buzzes every couple of seconds while a call rings; the ringtone
  /// itself comes from the core.
  private func buzz(_ on: Bool) {
    buzzing?.invalidate()
    buzzing = nil
    guard on else { return }
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    buzzing = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
      AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
  }
}

// MARK: Reading aloud

/// "miscord/speech": reading aloud with the system's voices, which speak on
/// the device. "available" says whether there are any; "voices" (a
/// language, "en", or nil) gives [{id, name, language}]; "speak" ({text,
/// voice, rate}, 1 the voice's own pace) says it after what's being said;
/// "stop" cuts it off and drops the rest. The same on iOS and macOS.
class MiscordSpeech {
  private static var held: MiscordSpeech?
  private let synthesizer = AVSpeechSynthesizer()
  private let channel: FlutterMethodChannel

  static func register(messenger: FlutterBinaryMessenger) {
    held = MiscordSpeech(messenger: messenger)
  }

  private init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "miscord/speech", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "available":
        result(!AVSpeechSynthesisVoice.speechVoices().isEmpty)
      case "voices":
        let language = call.arguments as? String
        let voices = AVSpeechSynthesisVoice.speechVoices()
          .filter { v in language.map { MiscordSpeech.first(v.language) == MiscordSpeech.first($0) } ?? true }
          .sorted { ($0.language, $0.name) < ($1.language, $1.name) }
          .map { ["id": $0.identifier, "name": $0.name, "language": $0.language] }
        result(voices)
      case "speak":
        let args = call.arguments as? [String: Any] ?? [:]
        let text = args["text"] as? String ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return result(false) }
        let utterance = AVSpeechUtterance(string: text)
        if let id = args["voice"] as? String, let voice = AVSpeechSynthesisVoice(identifier: id) {
          utterance.voice = voice
        }
        let rate = Float(args["rate"] as? Double ?? 1)
        utterance.rate = min(
          max(AVSpeechUtteranceDefaultSpeechRate * rate, AVSpeechUtteranceMinimumSpeechRate),
          AVSpeechUtteranceMaximumSpeechRate)
        self.synthesizer.speak(utterance)
        result(true)
      case "stop":
        self.synthesizer.stopSpeaking(at: .immediate)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func first(_ tag: String) -> String {
    String(tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? "").lowercased()
  }
}

/// "miscord/web_cookies": the web view's cookies, in the default website
/// data store that webview_flutter's views use, for signing in to another
/// chat app on its own page (web_sign_in.dart). Read whole, those a page's
/// scripts can't see included, as the bridge needs them.
class MiscordWebCookies {
  private static var channel: FlutterMethodChannel?

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "miscord/web_cookies", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard let args = call.arguments as? [String: Any],
        let url = (args["url"] as? String).flatMap({ URL(string: $0) }),
        let host = url.host
      else {
        return result(FlutterError(code: "bad_args", message: "no url", details: nil))
      }
      let store = WKWebsiteDataStore.default().httpCookieStore
      switch call.method {
      case "get":
        store.getAllCookies { cookies in
          let line = cookies
            .filter { MiscordWebCookies.matches(host: host, domain: $0.domain) }
            .map { "\($0.name)=\($0.value)" }
            .joined(separator: "; ")
          result(line)
        }
      case "set":
        let header = args["cookie"] as? String ?? ""
        guard let cookie = HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": header], for: url).first
        else { return result(nil) }
        store.setCookie(cookie) { result(nil) }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  /// Whether a request to [host] carries a cookie of [domain].
  static func matches(host: String, domain: String) -> Bool {
    let d = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
    return host == d || host.hasSuffix("." + d)
  }
}
