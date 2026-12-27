#if os(iOS)
import SwiftUI
import SafariServices

// 2026-12-27 Owner: „ohne Neuinstallation alles mögliche ändern wie die Großen“.
// Vom Server (app-config.json) steuerbar, ohne Update:
//  "msg":   {"id": "x1", "title": "…", "text": "…", "button": "OK", "url": "https://…", "link": "Öffnen", "minBuild": 0, "maxBuild": 999}
//           → einmaliges Pop-up pro id (für Neuigkeiten, Hinweise, Aktionen)
//  "maint": {"on": true, "title": "Wartung", "text": "…"} → Wartungsseite über der ganzen App
//  "pages": [{"title": "Weihnachtsaktion", "url": "https://filmfrei24.com/…"}] → zusätzliche Zeilen unter „Mein Bereich“, öffnen in der App

struct RemoteLayer5: ViewModifier {
    @ObservedObject var rc = RemoteCfg.live
    @State private var msg: [String: Any]? = nil
    @State private var web: URL? = nil
    private static let build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0

    func body(content: Content) -> some View {
        content
            .overlay { if let m = RemoteCfg.dict("maint"), m["on"] as? Bool == true { maint(m) } }
            .overlay { if let m = msg { popup(m).transition(.opacity) } }
            .animation(.easeOut(duration: 0.2), value: msg != nil)
            .sheet(item: Binding(get: { web.map { WebURL(url: $0) } }, set: { web = $0?.url })) { Safari5(url: $0.url).ignoresSafeArea() }
            .onAppear { check() }
            .onChange(of: rc.rev) { _ in check() }
            .onReceive(NotificationCenter.default.publisher(for: .ff24OpenWeb)) { n in if let u = n.object as? URL { web = u } }
    }

    private func check() {
        guard msg == nil, let m = RemoteCfg.dict("msg"), let id = m["id"] as? String, !id.isEmpty else { return }
        if UserDefaults.standard.bool(forKey: "rc.msg." + id) { return }
        if let lo = m["minBuild"] as? Int, Self.build < lo { return }
        if let hi = m["maxBuild"] as? Int, Self.build > hi { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { msg = m }
    }
    private func done(_ m: [String: Any]) {
        if let id = m["id"] as? String { UserDefaults.standard.set(true, forKey: "rc.msg." + id) }
        msg = nil
    }

    private func popup(_ m: [String: Any]) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { done(m) }
            VStack(spacing: 14) {
                if let t = m["title"] as? String, !t.isEmpty { Text(t).font(.inter(20, .bold)).foregroundColor(.white).multilineTextAlignment(.center) }
                if let t = m["text"] as? String, !t.isEmpty { Text(t).font(.inter(15)).foregroundColor(V5.text2).multilineTextAlignment(.center) }
                if let u = (m["url"] as? String).flatMap(URL.init(string:)) {
                    WhiteBtn5(label: m["link"] as? String ?? "ÖFFNEN", icon: nil) { done(m); web = u }.padding(.top, 6)
                }
                Button { done(m) } label: {
                    Text(m["button"] as? String ?? "OK").font(.inter(15, .semibold)).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 44)
                        .background(Capsule().fill(V5.chip)).overlay(Capsule().stroke(V5.chipLine, lineWidth: 1))
                }.buttonStyle(Shrink5())
            }
            .padding(24).frame(maxWidth: 360)
            .background(RoundedRectangle(cornerRadius: 16).fill(V5.sheet))
            .padding(.horizontal, 28)
        }
    }

    private func maint(_ m: [String: Any]) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "wrench.and.screwdriver.fill").font(.system(size: 44)).foregroundColor(V5.accent)
            Text(m["title"] as? String ?? "Wartung").font(.inter(24, .bold)).foregroundColor(.white)
            Text(m["text"] as? String ?? "FilmFrei24 ist gleich wieder da.").font(.inter(15)).foregroundColor(V5.text2).multilineTextAlignment(.center).padding(.horizontal, 32)
            Spacer()
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(V5.bg.ignoresSafeArea())
    }
}

extension Notification.Name { static let ff24OpenWeb = Notification.Name("ff24OpenWeb") }
/// Seite in der App öffnen (Safari-Ansicht)
func openWeb5(_ s: String) { if let u = URL(string: s) { NotificationCenter.default.post(name: .ff24OpenWeb, object: u) } }

private struct WebURL: Identifiable { let url: URL; var id: String { url.absoluteString } }
struct Safari5: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { let v = SFSafariViewController(url: url); v.preferredControlTintColor = UIColor(V5.accent); return v }
    func updateUIViewController(_ v: SFSafariViewController, context: Context) {}
}

/// Zusätzliche Seiten vom Server ("pages") als Zeilen unter „Mein Bereich“
struct RemotePages5: View {
    @ObservedObject var rc = RemoteCfg.live
    var body: some View {
        ForEach(Array((RemoteCfg.list("pages") ?? []).compactMap { $0 as? [String: Any] }.enumerated()), id: \.offset) { _, p in
            if let t = p["title"] as? String, let u = p["url"] as? String { row5(t) { openWeb5(u) } }
        }
    }
}
#endif
