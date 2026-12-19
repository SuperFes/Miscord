import Cocoa
import FlutterMacOS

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

    super.awakeFromNib()
  }
}
