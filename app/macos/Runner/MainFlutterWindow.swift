import AVFoundation
import Cocoa
import FlutterMacOS
import WebKit

class MainFlutterWindow: NSWindow {
  private var appIcon: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // The Dock icon while Miscord runs: the picture picked in the settings,
    // or nil for the bundle's own. Dart sends it again at each start.
    let icon = FlutterMethodChannel(
      name: "miscord/appIcon", binaryMessenger: flutterViewController.engine.binaryMessenger)
    icon.setMethodCallHandler { call, result in
      switch call.method {
      case "setDockIcon":
        if let png = call.arguments as? FlutterStandardTypedData {
          guard let image = NSImage(data: png.data) else {
            return result(FlutterError(code: "bad", message: "Not a picture", details: nil))
          }
          NSApp.applicationIconImage = image
        } else {
          NSApp.applicationIconImage = nil
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    appIcon = icon
    MiscordSpeech.register(messenger: flutterViewController.engine.binaryMessenger)
    MiscordWebCookies.register(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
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
