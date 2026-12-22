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
    let channel = FlutterMethodChannel(name: "swasthya_one/text_reader", binaryMessenger: messenger)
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

  /// Each piece of text with its corners, in pixels of the upright photo
  /// from the top left. The app puts them in rows, so a tilted photo or a
  /// table still reads in order.
  static func read(_ path: String) throws -> [[String: Any]] {
    guard let image = UIImage(contentsOfFile: path), let picture = image.cgImage else {
      throw Unreadable()
    }
    let orientation = orientation(of: image)
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    let handler = VNImageRequestHandler(cgImage: picture, orientation: orientation, options: [:])
    try handler.perform([request])

    // Sideways pictures are read upright, so their sides swap.
    let sideways: Set<CGImagePropertyOrientation> = [.left, .right, .leftMirrored, .rightMirrored]
    let (width, height) = sideways.contains(orientation)
      ? (Double(picture.height), Double(picture.width))
      : (Double(picture.width), Double(picture.height))
    // Vision's corners run from 0 to 1, from the bottom left.
    func point(_ p: CGPoint) -> [Double] { [Double(p.x) * width, (1 - Double(p.y)) * height] }
    return (request.results ?? []).compactMap { observation in
      guard let text = observation.topCandidates(1).first?.string else { return nil }
      return [
        "text": text,
        "corners": point(observation.topLeft) + point(observation.topRight)
          + point(observation.bottomRight) + point(observation.bottomLeft),
      ]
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
