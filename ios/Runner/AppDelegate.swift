import Flutter
import UIKit
import UserNotifications
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets reminders show and chime while the app is open too.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TextReader") {
      TextReader.register(with: registrar.messenger())
    }
  }
}

/// Reads the text in a photo with Apple's on-device recognition, which also
/// reads handwriting. Nothing leaves the phone.
enum TextReader {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "my_vitals/text_reader", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "read", let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let answer: Any
        do {
          answer = try read(path)
        } catch {
          answer = FlutterError(
            code: "read_failed", message: error.localizedDescription, details: nil)
        }
        DispatchQueue.main.async { result(answer) }
      }
    }
  }

  struct Unreadable: Error {}

  /// The lines of text, top to bottom. Pieces side by side, such as a name
  /// and its dose in separate columns, are joined into one line.
  static func read(_ path: String) throws -> [String] {
    guard let image = UIImage(contentsOfFile: path), let picture = image.cgImage else {
      throw Unreadable()
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    let handler = VNImageRequestHandler(
      cgImage: picture, orientation: orientation(of: image), options: [:])
    try handler.perform([request])

    // Bounding boxes start at the bottom left, from 0 to 1.
    let pieces = (request.results ?? []).compactMap { observation in
      observation.topCandidates(1).first.map { (text: $0.string, box: observation.boundingBox) }
    }
    var lines: [[(text: String, box: CGRect)]] = []
    for piece in pieces.sorted(by: { $0.box.midY > $1.box.midY }) {
      if let index = lines.firstIndex(where: { line in
        line.contains { abs($0.box.midY - piece.box.midY) < min($0.box.height, piece.box.height) / 2 }
      }) {
        lines[index].append(piece)
      } else {
        lines.append([piece])
      }
    }
    return lines.map { line in
      line.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ")
    }
  }

  static func orientation(of image: UIImage) -> CGImagePropertyOrientation {
    switch image.imageOrientation {
    case .up: return .up
    case .down: return .down
    case .left: return .left
    case .right: return .right
    case .upMirrored: return .upMirrored
    case .downMirrored: return .downMirrored
    case .leftMirrored: return .leftMirrored
    case .rightMirrored: return .rightMirrored
    @unknown default: return .up
    }
  }
}
