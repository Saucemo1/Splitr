import Flutter
import UIKit
import Vision
import VisionKit
import AVFoundation
import CoreMotion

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LiveReceiptScanner") {
      LiveReceiptScanner.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Links") {
      Links.register(with: registrar)
    }
  }
}

/// A live camera viewfinder that reads receipt text as the user aims, with
/// VisionKit's DataScannerViewController (iOS 16, A12 chip or later).
///
/// - Platform view `splitr/live_scanner_view`: the camera, with the text it
///   reads highlighted.
/// - Event channel `splitr/live_scanner/events`: a few times a second,
///   `{"lines": [{"text", "left", "top", "right", "bottom"}]}` with boxes
///   from 0 to 1 in the view (top-left origin), the same shape
///   `recognizeText` returns; or `{"error": "camera-unavailable"}`.
/// - Method channel `splitr/live_scanner`: `isSupported` (bool), and
///   `capture`, a JPEG of the receipt at full resolution.
final class LiveReceiptScanner: NSObject, FlutterPlugin, FlutterStreamHandler {
  static weak var active: LiveScannerPlatformView?

  /// The scanner holding the camera. Only one can: if an earlier one was
  /// never stopped, a new viewfinder stays black.
  @MainActor static weak var running: DataScannerViewController?
  static var sink: FlutterEventSink?

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = LiveReceiptScanner()
    let channel = FlutterMethodChannel(
      name: "splitr/live_scanner",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(plugin, channel: channel)
    FlutterEventChannel(
      name: "splitr/live_scanner/events",
      binaryMessenger: registrar.messenger()
    ).setStreamHandler(plugin)
    registrar.register(LiveScannerViewFactory(), withId: "splitr/live_scanner_view")
  }

  // Flutter calls plugins on the main thread.
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    MainActor.assumeIsolated {
      switch call.method {
      case "isSupported":
        result(DataScannerViewController.isSupported)
      case "capture":
        guard let view = Self.active else {
          result(FlutterError(code: "no-scanner", message: "The camera isn't open.", details: nil))
          return
        }
        view.capture(result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }


  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    Self.sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    Self.sink = nil
    return nil
  }
}

final class LiveScannerViewFactory: NSObject, FlutterPlatformViewFactory {
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    MainActor.assumeIsolated {
      let view = LiveScannerPlatformView(frame: frame)
      LiveReceiptScanner.active = view
      return view
    }
  }
}

/// Starts the camera when its view is on screen and stops it when it
/// leaves, and passes on what the scanner reads.
final class LiveScannerPlatformView: NSObject, FlutterPlatformView, DataScannerViewControllerDelegate {
  private let scanner: DataScannerViewController
  private let container: ScannerContainerView
  private var lastSent = Date.distantPast
  private var pendingSend = false
  private var latest: [RecognizedItem] = []
  private let sensors = ScanConditions()

  init(frame: CGRect) {
    let wanted = DataScannerViewController.supportedTextRecognitionLanguages.filter {
      $0.hasPrefix("en") || $0.hasPrefix("ar")
    }
    scanner = DataScannerViewController(
      recognizedDataTypes: [.text(languages: wanted)],
      qualityLevel: .accurate,
      recognizesMultipleItems: true,
      isHighFrameRateTrackingEnabled: false,
      isPinchToZoomEnabled: true,
      isGuidanceEnabled: false,
      isHighlightingEnabled: true
    )
    container = ScannerContainerView(frame: frame)
    super.init()
    scanner.delegate = self
    scanner.view.frame = container.bounds
    scanner.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    container.addSubview(scanner.view)
    // The scanner and sensors are held here, not through self: Flutter can
    // let go of this object before its view leaves the screen, and the
    // camera must still be stopped then, or the next viewfinder is black.
    let scanner = scanner, sensors = sensors
    container.onWindowChange = { [weak self] inWindow in
      if inWindow {
        self?.start()
      } else {
        MainActor.assumeIsolated {
          Self.stop(scanner)
          sensors.stop()
        }
      }
    }
  }

  func view() -> UIView { container }

  private func start() {
    // The scanner counts as unavailable until camera access is granted,
    // so ask first; only a refusal (or a restriction) is final.
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      break
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async { [weak self] in
          guard let self else { return }
          if granted {
            if self.container.window != nil { self.start() }
          } else {
            LiveReceiptScanner.sink?(["error": "camera-unavailable"])
          }
        }
      }
      return
    default:
      LiveReceiptScanner.sink?(["error": "camera-unavailable"])
      return
    }
    attachToParent()
    guard DataScannerViewController.isAvailable else {
      LiveReceiptScanner.sink?(["error": "camera-unavailable"])
      return
    }
    if let other = LiveReceiptScanner.running, other !== scanner {
      Self.stop(other)
    }
    do {
      try scanner.startScanning()
      LiveReceiptScanner.running = scanner
      sensors.start()
    } catch {
      LiveReceiptScanner.sink?(["error": "camera-unavailable"])
    }
  }

  /// The scanner's view is shown inside Flutter's, but the scanner itself
  /// must also be a child of Flutter's view controller: the camera needs
  /// its appear and disappear calls to take photos.
  /// Stops a scanner and takes it off Flutter's view controller.
  @MainActor static func stop(_ scanner: DataScannerViewController) {
    scanner.stopScanning()
    if scanner.parent != nil {
      scanner.willMove(toParent: nil)
      scanner.removeFromParent()
    }
    if LiveReceiptScanner.running === scanner { LiveReceiptScanner.running = nil }
  }

  deinit {
    let scanner = scanner, sensors = sensors
    DispatchQueue.main.async {
      MainActor.assumeIsolated {
        Self.stop(scanner)
        sensors.stop()
      }
    }
  }

  private func attachToParent() {
    guard scanner.parent == nil,
      let parent = container.window?.rootViewController
    else { return }
    parent.addChild(scanner)
    scanner.didMove(toParent: parent)
  }

  func capture(_ result: @escaping FlutterResult) {
    Task { @MainActor in
      do {
        let photo = try await scanner.capturePhoto()
        let data = await Task.detached { Self.jpeg(photo) }.value
        guard let data else {
          result(FlutterError(code: "capture-failed", message: "The photo could not be saved.", details: nil))
          return
        }
        result(FlutterStandardTypedData(bytes: data))
      } catch {
        result(FlutterError(code: "capture-failed", message: error.localizedDescription, details: nil))
      }
    }
  }

  /// The photo upright, at most 2400 points on its long side.
  nonisolated private static func jpeg(_ photo: UIImage) -> Data? {
    let longSide = max(photo.size.width, photo.size.height)
    let scale = min(1, 2400 / max(longSide, 1))
    let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      photo.draw(in: CGRect(origin: .zero, size: size))
    }
    return upright.jpegData(compressionQuality: 0.85)
  }

  // Updates come many times a second; at most about four are sent.
  func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
    send(allItems)
  }

  func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
    send(allItems)
  }

  func dataScanner(_ dataScanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
    send(allItems)
  }

  func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
    LiveReceiptScanner.sink?(["error": "camera-unavailable"])
  }

  private func send(_ items: [RecognizedItem]) {
    latest = items
    let wait = 0.25 - Date().timeIntervalSince(lastSent)
    if wait > 0 {
      guard !pendingSend else { return }
      pendingSend = true
      DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
        guard let self else { return }
        self.pendingSend = false
        self.send(self.latest)
      }
      return
    }
    lastSent = Date()
    let size = scanner.view.bounds.size
    guard size.width > 0, size.height > 0 else { return }
    let lines: [[String: Any]] = items.flatMap { item -> [[String: Any]] in
      guard case .text(let text) = item else { return [] }
      return Self.lines(of: text.transcript, in: text.bounds, size: size)
    }
    LiveReceiptScanner.sink?(["lines": lines])
  }
}

extension LiveScannerPlatformView {
  /// One entry per printed line of a recognized block, as the photo reader
  /// sends them: the camera may group several lines into one block, which
  /// is split evenly down its outline. Each line carries its slope (how far
  /// it drops per unit across, in the view's 0–1 coordinates), so a receipt
  /// held at an angle is straightened as a photo's is.
  nonisolated static func lines(
    of transcript: String,
    in b: RecognizedItem.Bounds,
    size: CGSize
  ) -> [[String: Any]] {
    let texts = transcript
      .split(whereSeparator: \.isNewline)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    guard !texts.isEmpty else { return [] }
    func mix(_ a: CGPoint, _ c: CGPoint, _ t: CGFloat) -> CGPoint {
      CGPoint(x: a.x + (c.x - a.x) * t, y: a.y + (c.y - a.y) * t)
    }
    let run = (b.topRight.x - b.topLeft.x) / size.width
    let slope: Double? = abs(run) >= 0.05
      ? Double(((b.topRight.y - b.topLeft.y) / size.height) / run)
      : nil
    let count = CGFloat(texts.count)
    return texts.enumerated().map { index, text in
      let t0 = CGFloat(index) / count, t1 = CGFloat(index + 1) / count
      let corners = [
        mix(b.topLeft, b.bottomLeft, t0), mix(b.topRight, b.bottomRight, t0),
        mix(b.topLeft, b.bottomLeft, t1), mix(b.topRight, b.bottomRight, t1),
      ]
      let xs = corners.map(\.x), ys = corners.map(\.y)
      var line: [String: Any] = [
        "text": text,
        "left": Double(xs.min()! / size.width),
        "top": Double(ys.min()! / size.height),
        "right": Double(xs.max()! / size.width),
        "bottom": Double(ys.max()! / size.height),
      ]
      if let slope, abs(slope) < 0.6 { line["slope"] = slope }
      return line
    }
  }
}

/// How the phone is being held, sent four times a second as
/// `{"conditions": {"motion"}}`: the fastest the phone turned since the
/// last report, in radians a second, from the gyroscope. Turning is what
/// blurs a photo.
final class ScanConditions {
  private let motion = CMMotionManager()
  private var peak = 0.0
  private var timer: Timer?

  func start() {
    guard timer == nil else { return }
    if motion.isDeviceMotionAvailable {
      motion.deviceMotionUpdateInterval = 1.0 / 30
      motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
        guard let self, let r = data?.rotationRate else { return }
        self.peak = max(self.peak, (r.x * r.x + r.y * r.y + r.z * r.z).squareRoot())
      }
    }
    timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
      self?.report()
    }
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    motion.stopDeviceMotionUpdates()
  }

  private func report() {
    LiveReceiptScanner.sink?(["conditions": ["motion": peak]])
    peak = 0
  }
}

/// Tells its owner when it is added to or taken off the screen.
final class ScannerContainerView: UIView {
  var onWindowChange: ((Bool) -> Void)?

  override func didMoveToWindow() {
    super.didMoveToWindow()
    onWindowChange?(window != nil)
  }
}

/// Opens a web page in the browser: method channel `splitr/links`, `open`
/// with the address. Returns whether it opened.
final class Links: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "splitr/links",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(Links(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "open" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard
      let address = call.arguments as? String,
      let url = URL(string: address),
      url.scheme == "https"
    else {
      result(false)
      return
    }
    UIApplication.shared.open(url) { result($0) }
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
          var line: [String: Any] = [
            "text": candidate.string,
            "left": Double(box.minX),
            "top": Double(1 - box.maxY),
            "right": Double(box.maxX),
            "bottom": Double(1 - box.minY),
          ]
          if let slope = Self.slope(of: candidate) { line["slope"] = slope }
          return line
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

extension ReceiptTextRecognizer {
  /// How far a line drops per unit across, from the middles of its first
  /// and last letters (Vision's own box for a line stays level on a
  /// tilted photo). Nil for lines too short to tell.
  static func slope(of text: VNRecognizedText) -> Double? {
    let string = text.string
    guard string.count >= 4 else { return nil }
    let first = string.startIndex..<string.index(after: string.startIndex)
    let last = string.index(before: string.endIndex)..<string.endIndex
    guard
      let a = (try? text.boundingBox(for: first))?.boundingBox,
      let b = (try? text.boundingBox(for: last))?.boundingBox
    else { return nil }
    let run = b.midX - a.midX
    guard abs(run) >= 0.05 else { return nil }
    // Vision's y grows upwards.
    return Double((a.midY - b.midY) / run)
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
