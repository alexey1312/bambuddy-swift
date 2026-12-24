import BambuddyCore
import LayerbayUI
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
    typealias SystemController = NSViewController
#else
    typealias SystemController = UIViewController
#endif

/// The share sheet of the system opens this controller with a link or a text.
final class ShareController: SystemController {
    #if os(macOS)
        override func loadView() {
            view = NSHostingView(rootView: content)
        }
    #else
        override func viewDidLoad() {
            super.viewDidLoad()
            let host = UIHostingController(rootView: content)
            addChild(host)
            host.view.frame = view.bounds
            host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(host.view)
            host.didMove(toParent: self)
        }
    #endif

    private var content: ShareView {
        ShareView(services: AppServices(
            store: KeychainSessionStore(),
            preferences: KeychainPreferenceStore(),
        )) { [weak self] in
            await self?.sharedText() ?? ""
        } onClose: { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    /// All links and texts of the request. The core finds the link of the model in them.
    private func sharedText() async -> String {
        var parts: [String] = []
        for case let item as NSExtensionItem in extensionContext?.inputItems ?? [] {
            for provider in item.attachments ?? [] {
                if let url = await provider.text(of: .url) {
                    parts.append(url)
                } else if let text = await provider.text(of: .plainText) {
                    parts.append(text)
                }
            }
            if let text = item.attributedContentText?.string {
                parts.append(text)
            }
        }
        return parts.joined(separator: "\n")
    }
}

@MainActor
private extension NSItemProvider {
    func text(of type: UTType) async -> String? {
        guard hasItemConformingToTypeIdentifier(type.identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            loadItem(forTypeIdentifier: type.identifier) { item, _ in
                let text = (item as? URL)?.absoluteString ?? (item as? String)
                    ?? (item as? Data).map { String(decoding: $0, as: UTF8.self) }
                continuation.resume(returning: text)
            }
        }
    }
}
