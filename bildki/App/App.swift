import SwiftUI
import os

@main
struct BildKIApp: App {
    @StateObject private var models = ModelStore.shared
    @StateObject private var gen = Generator.shared
    @StateObject private var gallery = Gallery.shared
    @StateObject private var logStore = AppLog.shared

    init() {
        // Sichere Wiederherstellung: lief beim letzten Mal eine Generierung und die App ist nicht sauber beendet worden?
        let d = UserDefaults.standard
        if d.bool(forKey: "laeuft") {
            log("Letzter Lauf wurde unerwartet beendet (vermutlich Speicherlimit). Tipp: Profil „Schnell“ wählen, andere Apps schließen.")
            d.set(true, forKey: "absturzHinweis")
        }
        d.set(false, forKey: "laeuft")
        log("App gestartet – \(Geraet.beschreibung)")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(models)
                .environmentObject(gen)
                .environmentObject(gallery)
                .environmentObject(logStore)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

enum Geraet {
    static var ramGB: Double { Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824 }
    static var beschreibung: String {
        var sys = utsname(); uname(&sys)
        let model = withUnsafePointer(to: &sys.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        return String(format: "%@, %.1f GB RAM, iOS %@", model, ramGB, UIDevice.current.systemVersion)
    }
    /// Speicher, den iOS dieser App noch erlaubt (grobe Schätzung).
    static var verfuegbarGB: Double { Double(os_proc_available_memory()) / 1_073_741_824 }
}

struct RootView: View {
    @State private var tab = 0
    @AppStorage("absturzHinweis") private var crashHint = false

    var body: some View {
        TabView(selection: $tab) {
            CreateView().tabItem { Label("Erstellen", systemImage: "sparkles") }.tag(0)
            EditView().tabItem { Label("Bearbeiten", systemImage: "wand.and.stars") }.tag(1)
            GalleryView().tabItem { Label("Galerie", systemImage: "photo.on.rectangle") }.tag(2)
            ModelsView().tabItem { Label("Modelle", systemImage: "cpu") }.tag(3)
            SettingsView().tabItem { Label("Einstellungen", systemImage: "gearshape") }.tag(4)
        }
        // Owner 02.01.: Modell gleich beim Start vorbereiten (beim allerersten Mal Neural-Engine-Übersetzung)
        .task { await Generator.shared.prepare() }
        .alert("Letzter Lauf abgebrochen", isPresented: $crashHint) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Die App wurde beim letzten Mal während der Generierung von iOS beendet – meist wegen zu wenig Arbeitsspeicher. Wähle unter Einstellungen das Profil „Schnell“ und schließe andere Apps.")
        }
    }
}
