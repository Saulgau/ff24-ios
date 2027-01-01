import Photos
import SwiftUI

@main
struct AufraeumenApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Theme.akzent)
        }
        .onChange(of: phase) { _, p in
            if p == .active { store.zugriffPruefen() }
        }
    }
}

enum Theme {
    static let akzent = Color(red: 0.55, green: 0.45, blue: 1.0)
    static let tuerkis = Color(red: 0.15, green: 0.82, blue: 0.76)
    static let karte = Color.white.opacity(0.07)
    static let hintergrund = LinearGradient(
        colors: [Color(red: 0.07, green: 0.06, blue: 0.16), Color(red: 0.02, green: 0.03, blue: 0.07)],
        startPoint: .top, endPoint: .bottom)
    static let verlauf = LinearGradient(colors: [akzent, tuerkis], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct RootView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        switch store.zugriff {
        case .unbekannt: WillkommenView()
        case .verweigert: VerweigertView()
        default: StartView()
        }
    }
}

enum Route: Hashable {
    case kategorie(Kategorie)
    case schnell([String], String)   // IDs, Titel
}

struct IDBox: Identifiable { let id: String }

// MARK: - Willkommen / Zugriff

struct WillkommenView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            ZStack {
                Circle().fill(Theme.verlauf).frame(width: 150, height: 150).blur(radius: 40).opacity(0.7)
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 76, weight: .semibold))
                    .foregroundStyle(Theme.verlauf)
            }
            Text("Fotos aufräumen").font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 14) {
                Punkt(symbol: "square.on.square", text: "Duplikate und ähnliche Fotos finden")
                Punkt(symbol: "wand.and.stars", text: "KI erkennt Screenshots, Unscharfes, Dunkles, Belege")
                Punkt(symbol: "lock.shield", text: "Alles bleibt auf dem iPhone – nichts wird hochgeladen")
                Punkt(symbol: "trash", text: "Gelöschtes landet in „Zuletzt gelöscht“ (30 Tage)")
            }
            .padding(.horizontal, 28)
            Spacer()
            Button { store.zugriffAnfragen() } label: {
                Text("Zugriff auf alle Fotos erlauben")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(Theme.verlauf, in: RoundedRectangle(cornerRadius: 16))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 24)
            Text("Bitte im nächsten Fenster „Vollzugriff“ wählen.")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.hintergrund.ignoresSafeArea())
    }
}

struct Punkt: View {
    let symbol: String
    let text: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.verlauf).frame(width: 30)
            Text(text).font(.callout)
        }
    }
}

struct VerweigertView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.badge.exclamationmark").font(.system(size: 60)).foregroundStyle(.orange)
            Text("Kein Zugriff auf Fotos").font(.title2.bold())
            Text("Ohne Zugriff kann die App nichts prüfen. Bitte in den Einstellungen bei „Fotos“ auf „Vollzugriff“ stellen.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 30)
            EinstellungenKnopf()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.hintergrund.ignoresSafeArea())
    }
}

struct EinstellungenKnopf: View {
    var body: some View {
        Button("Einstellungen öffnen") {
            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
        }
        .buttonStyle(.borderedProminent)
    }
}
