import ImageIO
import UIKit
import UniformTypeIdentifiers

final class ShareController: UIViewController {
    private var started = false
    private let message = UILabel()
    private let fm = FileManager.default
    private var pending: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        message.text = "Saving to ScanFam…"
        message.numberOfLines = 0
        message.textAlignment = .center
        message.frame = view.bounds.insetBy(dx: 24, dy: 16)
        message.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(message)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        guard (1...20).contains(providers.count),
              let group = Bundle.main.object(forInfoDictionaryKey: "ScanFamGroup") as? String,
              let root = fm.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            fail(); return
        }
        let inbox = root.appendingPathComponent("ImportQueue", isDirectory: true)
        let id = UUID().uuidString
        let work = inbox.appendingPathComponent("." + id, isDirectory: true)
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: true,
                                   attributes: [.protectionKey: FileProtectionType.complete])
            pending = work
            copyNext(providers, 0, work, inbox.appendingPathComponent(id))
        } catch { fail() }
    }

    private func copyNext(_ providers: [NSItemProvider], _ i: Int, _ work: URL, _ done: URL) {
        if i == providers.count {
            do {
                try fm.moveItem(at: work, to: done)
                pending = nil
                message.text = "Saved. Open ScanFam to review."
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                    self.extensionContext?.completeRequest(returningItems: nil)
                }
            } catch { fail() }
            return
        }
        let p = providers[i]
        let types = [("com.adobe.pdf","pdf"),("org.openxmlformats.wordprocessingml.document","docx"),
                     ("public.png","png"),("public.jpeg","jpg"),("public.image","image")]
        guard let type = types.first(where: { p.hasItemConformingToTypeIdentifier($0.0) }) else { fail(); return }
        p.loadFileRepresentation(forTypeIdentifier: type.0) { url, error in
            guard let url = url, error == nil else { DispatchQueue.main.async { self.fail() }; return }
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard size.isRegularFile == true, (size.fileSize ?? 0) > 0 else { throw CocoaError(.fileReadCorruptFile) }
                let prefix = work.appendingPathComponent(String(format: "%03d", i))
                if type.1 == "image" {
                    // Convert HEIC and other still images without decoding a full camera frame.
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                          let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: 3200
                          ] as CFDictionary),
                          let bytes = UIImage(cgImage: frame).jpegData(compressionQuality: 0.96)
                    else { throw CocoaError(.fileReadCorruptFile) }
                    try bytes.write(to: prefix.appendingPathExtension("jpg"), options: .completeFileProtection)
                } else {
                    let dest = prefix.appendingPathExtension(type.1)
                    try self.fm.copyItem(at: url, to: dest)
                    try self.fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: dest.path)
                }
                DispatchQueue.main.async { self.copyNext(providers, i+1, work, done) }
            } catch { DispatchQueue.main.async { self.fail() } }
        }
    }

    private func fail() {
        if let work = pending { try? fm.removeItem(at: work) }
        message.text = "Could not save to ScanFam. Try Import in the app."
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            self.extensionContext?.cancelRequest(withError: CocoaError(.fileReadUnknown))
        }
    }
}
