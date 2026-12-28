import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let backups = BackupFiles()
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let files = FlutterMethodChannel(
      name: "com.andrew.uangku/backups",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    files.setMethodCallHandler { [weak self] call, result in
      self?.backups.handle(call, result: result)
    }
    let appearance = FlutterMethodChannel(
      name: "com.andrew.uangku/appearance",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    appearance.setMethodCallHandler { call, result in
      let application = UIApplication.shared
      switch call.method {
      case "getPrivacyScreen":
        result(UserDefaults.standard.bool(forKey: SceneDelegate.privacyKey))
      case "setPrivacyScreen":
        guard let enabled = call.arguments as? Bool else {
          result(FlutterError(code: "invalid_privacy", message: "Expected a boolean", details: nil))
          return
        }
        UserDefaults.standard.set(enabled, forKey: SceneDelegate.privacyKey)
        result(nil)
      case "getLaunchArtwork":
        guard let image = UIImage(named: "LaunchImage"), let data = image.pngData() else {
          result(nil)
          return
        }
        result(["png": FlutterStandardTypedData(bytes: data), "scale": image.scale])
      case "getIcon":
        guard application.supportsAlternateIcons else {
          result(nil)
          return
        }
        switch application.alternateIconName {
        // White reuses the alternate icon identifier saved by earlier versions.
        case "AppIconLavender": result("white")
        case "AppIconMidnight": result("midnight")
        default: result("aqua")
        }
      case "setIcon":
        guard application.supportsAlternateIcons else {
          result(FlutterError(code: "unsupported", message: "Alternate icons are unavailable", details: nil))
          return
        }
        let iconName: String?
        switch call.arguments as? String {
        case "aqua": iconName = nil
        case "white": iconName = "AppIconLavender"
        case "midnight": iconName = "AppIconMidnight"
        default:
          result(FlutterError(code: "invalid_icon", message: "Unknown launcher icon", details: nil))
          return
        }
        application.setAlternateIconName(iconName) { error in
          if let error = error {
            result(FlutterError(code: "icon_change_failed", message: error.localizedDescription, details: nil))
          } else {
            result(nil)
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

private final class BackupFiles: NSObject, UIDocumentPickerDelegate {
  private var pending: FlutterResult?
  private var temporary: URL?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "hasGoogleClient" {
      let id = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String
      result(id?.first?.isNumber == true)
      return
    }
    guard pending == nil, var presenter = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap({ $0.windows })
      .first(where: { $0.isKeyWindow })?.rootViewController else {
      result(FlutterError(code: "busy", message: "Files unavailable", details: nil))
      return
    }
    while let shown = presenter.presentedViewController { presenter = shown }
    let picker: UIDocumentPickerViewController
    if call.method == "save", let args = call.arguments as? [String: Any],
       let data = args["bytes"] as? FlutterStandardTypedData,
       let name = args["name"] as? String {
      let file = FileManager.default.temporaryDirectory.appendingPathComponent(name)
      do {
        try data.data.write(to: file, options: [.atomic, .completeFileProtection])
      } catch {
        result(FlutterError(code: "file", message: "Cannot save backup", details: nil))
        return
      }
      temporary = file
      picker = UIDocumentPickerViewController(url: file, in: .exportToService)
    } else if call.method == "open" {
      picker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .import)
    } else {
      result(FlutterMethodNotImplemented)
      return
    }
    pending = result
    picker.delegate = self
    presenter.present(picker, animated: true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(nil)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let url = urls.first else { finish(nil); return }
    if temporary != nil {
      // Files does not always disclose the destination provider after export.
      finish(FileManager.default.isUbiquitousItem(at: url) ? "iCloud Drive" : "Files")
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      defer { try? FileManager.default.removeItem(at: url) }
      do {
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .contentModificationDateKey])
        guard info.isRegularFile == true, let size = info.fileSize, size <= 32 * 1024 * 1024
        else { throw CocoaError(.fileReadTooLarge) }
        let data = try Data(contentsOf: url)
        DispatchQueue.main.async {
          var file: [String: Any] = ["bytes": FlutterStandardTypedData(bytes: data), "name": url.lastPathComponent]
          if let date = info.contentModificationDate {
            file["modified"] = Int64(date.timeIntervalSince1970 * 1000)
          }
          self.finish(file)
        }
      } catch {
        DispatchQueue.main.async {
          self.finish(FlutterError(code: "file", message: "Cannot read backup", details: nil))
        }
      }
    }
  }

  private func finish(_ value: Any?) {
    if let file = temporary { try? FileManager.default.removeItem(at: file) }
    temporary = nil
    let callback = pending
    pending = nil
    callback?(value)
  }
}
