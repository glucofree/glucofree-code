import Flutter
import UIKit
import Vision
import ImageIO
import WidgetKit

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
    let widgetChannel = FlutterMethodChannel(
      name: "org.glucofree.cgm_app/widgets",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    widgetChannel.setMethodCallHandler { call, result in
      guard let defaults = UserDefaults(suiteName: "group.dev.tracciacgm.cgmApp") else {
        result(FlutterError(code: "widget_snapshot_failed", message: "Impossibile salvare i dati dei widget", details: nil))
        return
      }
      switch call.method {
      case "saveSnapshot":
        guard let snapshot = call.arguments as? [String: Any] else {
          result(FlutterError(code: "invalid_snapshot", message: nil, details: nil)); return
        }
        defaults.set(snapshot, forKey: "snapshot")
        if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
        result(nil)
      case "takeRoute":
        result(defaults.string(forKey: "pendingRoute"))
        defaults.removeObject(forKey: "pendingRoute")
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let channel = FlutterMethodChannel(
      name: "dev.tracciacgm.cgm_app/label_ocr",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "read" else { result(FlutterMethodNotImplemented); return }
      guard let path = (call.arguments as? [String: Any])?["path"] as? String else {
        result(FlutterError(code: "invalid_photo", message: nil, details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let url = URL(fileURLWithPath: path) as CFURL
          guard let source = CGImageSourceCreateWithURL(url, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
          else { throw CocoaError(.fileReadCorruptFile) }
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
          let raw = properties?[kCGImagePropertyOrientation as String] as? UInt32 ?? 1
          let orientation = CGImagePropertyOrientation(rawValue: raw) ?? .up
          let request = VNRecognizeTextRequest()
          request.recognitionLevel = .accurate
          request.usesLanguageCorrection = false
          try VNImageRequestHandler(cgImage: image, orientation: orientation).perform([request])
          var words: [[String: Any]] = []
          for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let value = candidate.string
            let tokens = try NSRegularExpression(pattern: "\\S+")
            for match in tokens.matches(in: value, range: NSRange(value.startIndex..<value.endIndex, in: value)) {
              guard let range = Range(match.range, in: value),
                    let token = try? candidate.boundingBox(for: range)
              else { continue }
              let box = token.boundingBox
              words.append([
                "text": String(value[range]), "left": Double(box.minX), "top": Double(1 - box.maxY),
                "right": Double(box.maxX), "bottom": Double(1 - box.minY)
              ])
            }
          }
          DispatchQueue.main.async { result(words) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "ocr_failed", message: nil, details: nil))
          }
        }
      }
    }
  }
}
