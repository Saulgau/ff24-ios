import SwiftUI
import PhotosUI

/// Foto bearbeiten (Stufe 1: Foto-zu-Bild per Text). Das Original bleibt unverändert.
struct EditView: View {
    @EnvironmentObject var gen: Generator
    @EnvironmentObject var models: ModelStore
    @EnvironmentObject var gallery: Gallery
    @State private var pick: PhotosPickerItem?
    @State private var original: UIImage?
    @State private var results: [UIImage] = []     // Verlauf für Rückgängig/Wiederholen
    @State private var index = -1
    @State private var s = GenSettings()
    @State private var camera = false
    @State private var compare: CGFloat = 0.5
    @FocusState private var focus: Bool

    private var current: UIImage? { index >= 0 && index < results.count ? results[index] : nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let original {
                        compareView(original)
                        if !results.isEmpty {
                            HStack {
                                Button { index -= 1 } label: { Label("Rückgängig", systemImage: "arrow.uturn.backward") }.disabled(index < 0)
                                Spacer()
                                Button { index += 1 } label: { Label("Wiederholen", systemImage: "arrow.uturn.forward") }.disabled(index >= results.count - 1)
                            }.font(.subheadline).buttonStyle(.bordered)
                        }
                    }
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pick, matching: .images) {
                            Label(original == nil ? "Foto auswählen" : "Anderes Foto", systemImage: "photo").frame(maxWidth: .infinity).frame(height: original == nil ? 64 : 46)
                        }.buttonStyle(.borderedProminent)
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { camera = true } label: { Image(systemName: "camera").frame(width: 46, height: original == nil ? 64 : 46) }.buttonStyle(.bordered)
                        }
                    }
                    if original != nil {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Was soll sich ändern?").font(.subheadline.weight(.semibold))
                            TextField("z. B. rote Lederjacke, Hintergrund: verschneite Berge", text: $s.prompt, axis: .vertical)
                                .lineLimit(2...5).focused($focus)
                                .padding(12).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading) {
                                Text(String(format: "Veränderungsstärke: %d %%", Int(s.strength * 100)))
                                Slider(value: $s.strength, in: 0.15...0.95, step: 0.05)
                                Text("Wenig = Foto bleibt fast gleich (Gesicht bleibt eher erhalten), viel = stärkere Änderung").font(.caption).foregroundStyle(.secondary)
                            }
                        }.card()
                        SettingsBlock(s: $s)
                        ProgressPanel()
                        BigButton(title: gen.isBusy ? "Läuft …" : "Bearbeiten", icon: "wand.and.stars", busy: gen.isBusy) {
                            focus = false
                            guard let base = original else { return }
                            Task {
                                if let r = await gen.generate(s, start: base) {
                                    results = Array(results.prefix(index + 1)) + [r.image]; index = results.count - 1
                                    compare = 0.5
                                    gallery.add(r, settings: s, edit: true)
                                }
                            }
                        }
                        .disabled(gen.isBusy || s.prompt.isEmpty || models.active == nil)
                        .opacity(gen.isBusy || s.prompt.isEmpty ? 0.6 : 1)
                        Text("Folgt in Stufe 2: Maskenpinsel (Inpainting), Outpainting, Objekte gezielt entfernen.").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Bearbeiten")
            .onChange(of: pick) { _, item in
                Task {
                    if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) { setOriginal(img) }
                }
            }
            .sheet(isPresented: $camera) { CameraPicker { setOriginal($0) }.ignoresSafeArea() }
        }
    }

    private func setOriginal(_ img: UIImage) {
        original = img.normalized(); results = []; index = -1; compare = 0.5
    }

    /// Vorher-Nachher mit Schieber (links Original, rechts Ergebnis).
    @ViewBuilder private func compareView(_ orig: UIImage) -> some View {
        let after = gen.state == .running ? (gen.preview ?? current) : current
        GeometryReader { g in
            let w = g.size.width, hh = g.size.height
            ZStack(alignment: .leading) {
                Image(uiImage: orig).resizable().scaledToFill().frame(width: w, height: hh).clipped()
                if let after {
                    Image(uiImage: after).resizable().scaledToFill().frame(width: w, height: hh).clipped()
                        .mask(HStack(spacing: 0) { Color.clear.frame(width: w * compare); Color.black })
                    Rectangle().fill(.white).frame(width: 2).offset(x: w * compare - 1)
                    Circle().fill(.white).frame(width: 28, height: 28).overlay(Image(systemName: "arrow.left.and.right").font(.caption.bold()).foregroundStyle(.black))
                        .offset(x: w * compare - 14)
                }
            }
            .overlay(alignment: .topLeading) { if after != nil { Text("Vorher").font(.caption2.bold()).padding(6).glass(8).padding(8) } }
            .overlay(alignment: .topTrailing) { if after != nil { Text("Nachher").font(.caption2.bold()).padding(6).glass(8).padding(8) } }
        }
        .aspectRatio(orig.size.width / max(orig.size.height, 1), contentMode: .fit)
        .frame(maxHeight: 460)   // Hochformat nicht bildschirmfüllend – Einstellungen bleiben erreichbar
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        // Owner 02.01.: Wischen auf dem Bild hat das Scrollen blockiert → Vergleich über eigenen Schieber darunter
        if after != nil {
            HStack(spacing: 10) {
                Text("Nachher").font(.caption2.bold()).foregroundStyle(.secondary)
                Slider(value: $compare, in: 0...1)   // 0 = ganz Nachher, 1 = ganz Vorher
                Text("Vorher").font(.caption2.bold()).foregroundStyle(.secondary)
            }
        }
    }
}

extension UIImage {
    /// Ausrichtung fest einrechnen (Kamera-Fotos sind sonst gedreht).
    func normalized() -> UIImage {
        if imageOrientation == .up { return self }
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = scale
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController(); p.sourceType = .camera; p.delegate = context.coordinator; return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(self) }
    final class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
