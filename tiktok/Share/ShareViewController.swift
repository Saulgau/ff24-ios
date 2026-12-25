// Teilen-Erweiterung: in TikTok „Teilen“ → „Mehr“ → „TikTok DL“ lädt direkt und speichert in Fotos.
import UIKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ShareModel: ObservableObject {
    @Published var status = "Link wird gesucht …"
    @Published var progress = 0.0
    @Published var state = 0   // 0 läuft, 1 fertig, 2 Fehler
}

struct ShareView: View {
    @ObservedObject var m: ShareModel
    let close: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            Group {
                switch m.state {
                case 1: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case 2: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                default: Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color(red: 254 / 255, green: 44 / 255, blue: 85 / 255))
                }
            }
            .font(.system(size: 54))
            Text(m.status).font(.headline).multilineTextAlignment(.center)
            if m.state == 0 { ProgressView(value: m.progress).tint(Color(red: 37 / 255, green: 244 / 255, blue: 238 / 255)) }
            Button(m.state == 0 ? "Abbrechen" : "Fertig", action: close)
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .tint(Color(red: 254 / 255, green: 44 / 255, blue: 85 / 255))
        }
        .padding(28)
        .frame(maxWidth: 360)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.45))
        .preferredColorScheme(.dark)
    }
}

final class ShareViewController: UIViewController {
    private let model = ShareModel()
    private var task: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        let host = UIHostingController(rootView: ShareView(m: model) { [weak self] in self?.finish() })
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        task = Task { await run() }
    }

    private func finish() {
        task?.cancel()
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func findText() async -> String? {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        var texts: [String] = items.compactMap { $0.attributedContentText?.string }
        for item in items {
            for p in item.attachments ?? [] {
                if p.hasItemConformingToTypeIdentifier(UTType.url.identifier),
                   let u = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                    texts.insert(u.absoluteString, at: 0)
                } else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                          let s = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                    texts.append(s)
                }
            }
        }
        return texts.first { Downloader.link(in: $0) != nil }
    }

    private func run() async {
        guard let text = await findText(), let link = Downloader.link(in: text) else {
            model.state = 2; model.status = "Kein TikTok-Link gefunden."; return
        }
        do {
            let done = try await Downloader.fetch(link) { [weak self] s, p in self?.model.status = s; self?.model.progress = p }
            model.status = "Speichere in Fotos …"; model.progress = 0.95
            try await Downloader.saveToPhotos(done)
            History.add(done, link: link)
            Downloader.cleanup(done)
            let n = done.local.count
            model.state = 1
            model.status = done.isPhoto ? (n == 1 ? "1 Bild in Fotos gespeichert" : "\(n) Bilder in Fotos gespeichert") : "Video in Fotos gespeichert"
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if !Task.isCancelled { finish() }
        } catch {
            if Task.isCancelled { return }
            model.state = 2; model.status = error.localizedDescription
        }
    }
}
