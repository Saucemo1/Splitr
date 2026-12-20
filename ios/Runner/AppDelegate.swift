import Flutter
import UIKit
import Vision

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ReceiptTextRecognizer") {
      ReceiptTextRecognizer.register(with: registrar)
    }
  }
}

/// Reads the text on a receipt photo with Apple Vision, on the phone and for
/// free. Returns one entry per line of text Vision found, with its box in
/// image coordinates from 0 to 1, top-left origin:
/// `[{"text", "left", "top", "right", "bottom"}]`.
/// Dart (lib/services/receipt_text_parser.dart) turns the lines into a bill.
final class ReceiptTextRecognizer: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "splitr/text_recognition",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(ReceiptTextRecognizer(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "recognizeText" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard
      let data = (call.arguments as? FlutterStandardTypedData)?.data,
      let image = UIImage(data: data),
      let cgImage = image.cgImage
    else {
      result(FlutterError(code: "bad-image", message: "The receipt image could not be read.", details: nil))
      return
    }
    let orientation = CGImagePropertyOrientation(image.imageOrientation)

    DispatchQueue.global(qos: .userInitiated).async {
      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      if #available(iOS 16.0, *) {
        request.automaticallyDetectsLanguage = true
      }
      let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation)
      do {
        try handler.perform([request])
        let lines: [[String: Any]] = (request.results ?? []).compactMap { observation in
          guard let candidate = observation.topCandidates(1).first else { return nil }
          // Vision boxes are normalised with a bottom-left origin.
          let box = observation.boundingBox
          return [
            "text": candidate.string,
            "left": Double(box.minX),
            "top": Double(1 - box.maxY),
            "right": Double(box.maxX),
            "bottom": Double(1 - box.minY),
          ]
        }
        DispatchQueue.main.async { result(lines) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "recognition-failed", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}

extension CGImagePropertyOrientation {
  init(_ orientation: UIImage.Orientation) {
    switch orientation {
    case .up: self = .up
    case .upMirrored: self = .upMirrored
    case .down: self = .down
    case .downMirrored: self = .downMirrored
    case .left: self = .left
    case .leftMirrored: self = .leftMirrored
    case .right: self = .right
    case .rightMirrored: self = .rightMirrored
    @unknown default: self = .up
    }
  }
}
