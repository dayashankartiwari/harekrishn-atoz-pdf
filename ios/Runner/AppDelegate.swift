import CryptoKit
import Flutter
import Security
import UserNotifications
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let visionChannelName = "com.scanfam.vision_ocr"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let ms = Int64(Date().timeIntervalSince1970 * 1000)
    NSLog("[SPLASH] native_didFinishLaunching t=\(ms) hasLaunchOpts=\(launchOptions != nil)")
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let ms = Int64(Date().timeIntervalSince1970 * 1000)
    NSLog("[SPLASH] native_didInitializeEngine t=\(ms)")
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let inbox = engineBridge.pluginRegistry.registrar(forPlugin: "ScanFamShareInbox") {
      let bridge = FlutterMethodChannel(name: "com.scanfam.inbox", binaryMessenger: inbox.messenger())
      bridge.setMethodCallHandler { call, reply in
        guard call.method == "root" else { reply(FlutterMethodNotImplemented); return }
        guard let group = Bundle.main.object(forInfoDictionaryKey: "ScanFamGroup") as? String else { reply(nil); return }
        reply(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.path)
      }
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ScanFamVisionOCR") {
      let channel = FlutterMethodChannel(
        name: visionChannelName,
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleVisionCall(call, result: result)
      }
    }
    if let vaultRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "ScanFamVault") {
      let vaultChannel = FlutterMethodChannel(
        name: "com.scanfam.vault",
        binaryMessenger: vaultRegistrar.messenger()
      )
      vaultChannel.setMethodCallHandler { [weak self] call, result in
        self?.handleVaultCall(call, result: result)
      }
    }
  }

  private let vaultService = "com.scanfam.vault"
  private let vaultAccount = "safe_folder_aes256"

  private func getOrCreateVaultKey() throws -> SymmetricKey {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: vaultService,
      kSecAttrAccount as String: vaultAccount,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecSuccess, let data = item as? Data, data.count == 32 {
      return SymmetricKey(data: data)
    }
    if status != errSecItemNotFound {
      throw NSError(domain: vaultService, code: Int(status), userInfo: [NSLocalizedDescriptionKey: "Keychain read failed (\(status))"])
    }
    let key = SymmetricKey(size: .bits256)
    let keyData = key.withUnsafeBytes { Data($0) }
    let addQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: vaultService,
      kSecAttrAccount as String: vaultAccount,
      kSecValueData as String: keyData,
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
    guard addStatus == errSecSuccess else {
      throw NSError(domain: vaultService, code: Int(addStatus), userInfo: [NSLocalizedDescriptionKey: "Keychain write failed (\(addStatus))"])
    }
    return key
  }

  private func handleVaultCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let typedData = args["data"] as? FlutterStandardTypedData else {
      result(FlutterError(code: "invalid_args", message: "Missing data bytes", details: nil))
      return
    }
    let input = typedData.data
    do {
      let key = try getOrCreateVaultKey()
      switch call.method {
      case "encrypt":
        let sealed = try AES.GCM.seal(input, using: key)
        guard let combined = sealed.combined else {
          result(FlutterError(code: "vault_error", message: "Combined representation unavailable", details: nil))
          return
        }
        result(FlutterStandardTypedData(bytes: combined))
      case "decrypt":
        let box = try AES.GCM.SealedBox(combined: input)
        let plain = try AES.GCM.open(box, using: key)
        result(FlutterStandardTypedData(bytes: plain))
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(FlutterError(code: "vault_error", message: error.localizedDescription, details: nil))
    }
  }

  private func handleVisionCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "recognizeText" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [String: Any],
          let path = args["path"] as? String else {
      result(FlutterError(code: "invalid_args", message: "Missing image path", details: nil))
      return
    }
    let script = (args["script"] as? String) ?? "latin"

    DispatchQueue.global(qos: .userInitiated).async {
      guard let image = UIImage(contentsOfFile: path),
            let cgImage = image.cgImage else {
        DispatchQueue.main.async {
          result(FlutterError(code: "invalid_image", message: "Could not load image", details: nil))
        }
        return
      }
      let imgW = Double(cgImage.width)
      let imgH = Double(cgImage.height)
      let orientation = Self.cgOrientation(from: image.imageOrientation)

      let request = VNRecognizeTextRequest { req, error in
        if let error = error {
          DispatchQueue.main.async {
            result(FlutterError(code: "vision_error", message: error.localizedDescription, details: nil))
          }
          return
        }
        let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
        var linesPayload: [[String: Any]] = []
        linesPayload.reserveCapacity(observations.count)

        for obs in observations {
          guard let best = obs.topCandidates(1).first else { continue }
          let fullText = best.string
          let lineRect = VNImageRectForNormalizedRect(obs.boundingBox, Int(imgW), Int(imgH))
          // Convert Vision bottom-left origin to top-left pixel coordinates.
          let lineTop = imgH - Double(lineRect.maxY)
          let lineBottom = imgH - Double(lineRect.minY)

          var wordsPayload: [[String: Any]] = []
          var searchStart = fullText.startIndex
          let tokens = fullText.split(whereSeparator: { $0.isWhitespace })
          for tok in tokens {
            if let range = fullText.range(of: tok, range: searchStart..<fullText.endIndex) {
              searchStart = range.upperBound
              if let boxObs = try? best.boundingBox(for: range) {
                let wr = VNImageRectForNormalizedRect(boxObs.boundingBox, Int(imgW), Int(imgH))
                wordsPayload.append([
                  "text": String(tok),
                  "left": Double(wr.minX),
                  "top": imgH - Double(wr.maxY),
                  "right": Double(wr.maxX),
                  "bottom": imgH - Double(wr.minY),
                ])
              } else {
                wordsPayload.append([
                  "text": String(tok),
                  "left": Double(lineRect.minX),
                  "top": lineTop,
                  "right": Double(lineRect.maxX),
                  "bottom": lineBottom,
                ])
              }
            }
          }

          linesPayload.append([
            "text": fullText,
            "left": Double(lineRect.minX),
            "top": lineTop,
            "right": Double(lineRect.maxX),
            "bottom": lineBottom,
            "words": wordsPayload,
          ])
        }

        DispatchQueue.main.async {
          result([
            "width": Int(imgW),
            "height": Int(imgH),
            "lines": linesPayload,
          ])
        }
      }

      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      if let supported = try? request.supportedRecognitionLanguages() {
        let preferred = Self.preferredLanguages(for: script)
        let filtered = preferred.filter { supported.contains($0) }
        if !filtered.isEmpty {
          request.recognitionLanguages = filtered
        }
      }

      let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
      do {
        try handler.perform([request])
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "vision_perform_error", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private static func preferredLanguages(for script: String) -> [String] {
    switch script {
    case "chinese":
      return ["zh-Hans", "zh-Hant", "en-US"]
    case "japanese":
      return ["ja-JP", "en-US"]
    case "korean":
      return ["ko-KR", "en-US"]
    case "devanagari":
      return ["hi-IN", "mr-IN", "en-US"]
    default:
      return ["en-US"]
    }
  }

  private static func cgOrientation(from ui: UIImage.Orientation) -> CGImagePropertyOrientation {
    switch ui {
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
