import Flutter
import UIKit

/// Files opened with "Open in ScanFam" are copied into the shared ImportQueue folder,
/// the same place the share extension uses, and the app reads them from there.
enum ScanFamOpenInbox {
  static func save(_ urls: [URL]) {
    guard let group = Bundle.main.object(forInfoDictionaryKey: "ScanFamGroup") as? String,
          let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
      NSLog("[ScanFam] Open in: app group folder not available")
      return
    }
    let batch = root.appendingPathComponent("ImportQueue/\(UUID().uuidString)")
    var count = 0
    for url in urls {
      var ext = url.pathExtension.lowercased()
      if ext == "jpeg" { ext = "jpg" }
      guard ["pdf", "docx", "jpg", "png"].contains(ext) else {
        NSLog("[ScanFam] Open in: skipped unsupported file type \(ext)")
        continue
      }
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      do {
        try FileManager.default.createDirectory(at: batch, withIntermediateDirectories: true)
        let name = String(format: "%03d.%@", count, ext)
        try FileManager.default.copyItem(at: url, to: batch.appendingPathComponent(name))
        count += 1
      } catch {
        NSLog("[ScanFam] Open in: could not copy file: \(error)")
      }
    }
  }
}

class SceneDelegate: FlutterSceneDelegate {
  private var privacyOverlay: UIView?

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    ScanFamOpenInbox.save(connectionOptions.urlContexts.map { $0.url })
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    ScanFamOpenInbox.save(URLContexts.map { $0.url })
    super.scene(scene, openURLContexts: URLContexts)
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard UserDefaults.standard.bool(forKey: "flutter.app_lock"),
          privacyOverlay == nil,
          let windowScene = scene as? UIWindowScene,
          let window = windowScene.windows.first else { return }
    let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    blur.frame = window.bounds
    blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    blur.tag = 98765
    window.addSubview(blur)
    privacyOverlay = blur
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    privacyOverlay?.removeFromSuperview()
    privacyOverlay = nil
  }
}
