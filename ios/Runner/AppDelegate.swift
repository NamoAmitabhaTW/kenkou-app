import Flutter
import UIKit
import firebase_app_check

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let registrar = registrar(forPlugin: "FirebaseAppCheckPluginEarly") {
      FirebaseAppCheckPlugin.register(with: registrar)
    }
    GeneratedPluginRegistrant.register(with: self)
    registerSystemChannel()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func registerSystemChannel() {
    guard let registrar = registrar(forPlugin: "KenkouSystemChannel") else { return }
    let channel = FlutterMethodChannel(
      name: "tw.aarontsai.kenkou/system", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "openAppSettings":
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
          result(false)
          return
        }
        UIApplication.shared.open(url) { opened in result(opened) }
      case "freeBytes":
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        result(values?.volumeAvailableCapacityForImportantUsage.map { NSNumber(value: $0) })
      case "excludeFromBackup":
        guard let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
          result(FlutterError(code: "bad_args", message: "path is required", details: nil))
          return
        }
        var url = URL(fileURLWithPath: path, isDirectory: true)
        do {
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try url.setResourceValues(values)
          result(true)
        } catch {
          result(FlutterError(code: "set_failed", message: error.localizedDescription, details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
