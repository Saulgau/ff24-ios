import SwiftUI
#if os(iOS)
import AuthenticationServices
#endif

enum Route: Hashable {
    case title(String)                       // Item.key
    case list(kind: String, g: String, s: String)
    case cont, settings, support, feedback, ticket(String), iptv, forgot, login(register: Bool)
    case mylist5, appsettings5, konto5        // 2026-12-26 v5-Unterseiten
}

/// verzögert auf dem Hauptthread ausführen (MainActor-sicher, statt DispatchQueue.main.asyncAfter)
func mainAfter(_ s: Double, _ f: @escaping @MainActor () -> Void) {
    Task { @MainActor in try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)); f() }
}

struct TextSheet: Identifiable { let id = UUID(); let title: String; let text: String }

struct PickerSpec: Identifiable {
    let id = UUID()
    let options: [String]
    let sel: String
    let pick: (String) -> Void
}

struct PlayRequest: Identifiable {
    let id = UUID()
    var type = "f", itemId = "", season = 1, ep = 1
    var start: Double = -1
    var trailer: (url: String, title: String)? = nil
}

/// Navigation + Abspielen, wie Nav in der Android-App.
@MainActor
final class Router: ObservableObject {
    @Published var tab = "home"
    @Published var path = NavigationPath()
    /// 2026-12-26 Owner: Player soll nicht erst hochkant aufgehen und dann quer springen. Ablauf am iPhone:
    /// schwarz abblenden → im Dunkeln drehen → Player ohne Hochschieben zeigen; beim Schließen umgekehrt.
    /// `play` = Wunsch (wie bisher überall gesetzt), `shown` = tatsächlich gezeigter Player (fullScreenCover).
    static weak var current: Router?
    @Published var shown: PlayRequest?
    @Published var curtain = false
    @Published var play: PlayRequest? { didSet { stagePlay(oldValue) } }
    @Published var toast: String?
    @Published var menuFor: Item?
    /// v5-Auswahl (Staffel/Kategorie) über ALLEM inkl. Tab-Leiste, wie Vorlage IMG_0691
    @Published var picker: PickerSpec?
    @Published var textSheet: TextSheet?

    init() { Router.current = self }

    private var smoothRotate: Bool {
        #if os(iOS)
        return UIDevice.current.userInterfaceIdiom == .phone && RemoteCfg.bool("player.smoothRotate", true)
        #else
        return false
        #endif
    }
    private func stagePlay(_ old: PlayRequest?) {
        guard play?.id != old?.id else { return }
        guard let r = play else { if shown != nil { closePlayer() }; return }
        guard smoothRotate else { shown = r; return }
        // 2026-12-27 Owner: Öffnen wie Schließen – Seite weich abdunkeln, im Schwarz (ohne Drehanimation) drehen,
        // Player blendet sich dann selbst aus dem Schwarz auf (PlayerView.appearing)
        withAnimation(.easeIn(duration: 0.22)) { curtain = true }
        mainAfter(0.22) {
            Orientation.landscape(true, animated: false)
            mainAfter(0.3) {
                guard self.play?.id == r.id else { withAnimation(.easeOut(duration: 0.3)) { self.curtain = false }; return }
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { self.shown = r }
                mainAfter(0.6) { self.curtain = false }
            }
        }
    }
    func closePlayer() {
        guard smoothRotate else { shown = nil; if play != nil { play = nil }; return }
        // 2026-12-26 Owner: Schließen ohne Drehanimation – Player ist schon schwarz (PlayerView.close), hier hinter
        // der Schwarzblende ohne UIKit-Animation hochkant drehen, dann die App weich einblenden.
        curtain = true
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { shown = nil }
        if play != nil { play = nil }
        Orientation.landscape(false, animated: false)
        mainAfter(0.5) { withAnimation(.easeOut(duration: 0.35)) { self.curtain = false } }
    }

    func open(_ it: Item) { path.append(Route.title(it.key)) }
    func list(_ kind: String, g: String = "", s: String = "") { path.append(Route.list(kind: kind, g: g, s: s)) }
    func go(_ r: Route) { path.append(r) }

    /// Direktlinks vom Apple-TV-Startbildschirm (Top Shelf): filmfrei24://title/f:ID bzw. filmfrei24://play/f:ID
    func deep(_ u: URL) async {
        guard u.scheme == "filmfrei24" || u.scheme == "ff24neu", let host = u.host, host == "title" || host == "play" else { return }
        let key = u.lastPathComponent.removingPercentEncoding ?? u.lastPathComponent
        for _ in 0..<60 where Store.shared.web.by[key] == nil { try? await Task.sleep(nanoseconds: 250_000_000) }   // Katalog lädt noch
        guard let it = Store.shared.web.by[key] else { return }
        play = nil
        switchTab("home")
        open(it)
        if host == "play" { playItem(it) }
    }
    func switchTab(_ t: String) { tab = t; path = NavigationPath() }

    func route(_ r: String) {
        if KidsCfg.active && Kids.blocked.contains(r) { switchTab("home"); return }
        switch r {
        case "kinder": switchTab("kinder")
        case "filme", "serien":
            #if os(tvOS)
            switchTab(r)
            #else
            if RemoteCfg.bool("ui.v4", true) { switchTab(r) } else { list(r) }
            #endif
        case "weiterschauen": go(.cont)
        case "support":
            #if os(tvOS)
            switchTab("support")
            #else
            go(.support)
            #endif
        case "iptv": go(.iptv)
        case "wuensche", "konto", "nachrichten", "suche", "home", "downloads": switchTab(r)
        default: switchTab("home")
        }
    }

    func playItem(_ it: Item) {
        if it.soon > 0 { toast = it.soon == 2 ? "Wird gerade aktualisiert – bald wieder da." : "Bald verfügbar"; return }
        Task {
            let s = Store.shared
            guard let t = await s.playTarget(it) else { toast = "Noch keine Folgen verfügbar."; return }
            play = it.isSeries ? PlayRequest(type: "s", itemId: it.id, season: t.season, ep: t.ep, start: t.start)
                               : PlayRequest(type: "f", itemId: it.id, start: t.start)
        }
    }
    /// 2026-10-23: „Von vorne“ – Film bzw. zuletzt angefangene Folge ab 0:00
    func playFromStart(_ it: Item) {
        if !it.isSeries { play = PlayRequest(type: "f", itemId: it.id, start: 0); return }
        if let p = Store.shared.last(it), let s = p.season { play = PlayRequest(type: "s", itemId: it.id, season: s, ep: p.episode ?? 1, start: 0) } else { playItem(it) }
    }
    func playEpisode(_ id: String, _ s: Int, _ e: Int, start: Double) { play = PlayRequest(type: "s", itemId: id, season: s, ep: e, start: start) }
    func trailer(_ it: Item, _ url: String) { play = PlayRequest(trailer: (url, it.title)) }
    #if os(iOS)
    /// 2026-10-22: Heruntergeladenes abspielen (PlayerModel nimmt automatisch die lokale Datei).
    func playDownload(_ d: DLItem) { play = PlayRequest(type: d.type, itemId: d.itemId, season: d.season ?? 1, ep: d.ep ?? 1, start: -1) }
    #endif

    /// Nur Google-Login und Stripe-Bezahlseite gehen in den Browser.
    func browser(_ url: String) {
        #if os(iOS)
        if let u = URL(string: url) { UIApplication.shared.open(u) }
        #endif
    }

    #if os(iOS)
    private var authSession: ASWebAuthenticationSession?
    private let ctxProvider = AuthContext()
    func googleLogin() {
        let s = ASWebAuthenticationSession(url: URL(string: "\(BASE)/api/app.php?action=google_start")!, callbackURLScheme: "filmfrei24") { url, _ in
            guard let url, let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else {
                Task { @MainActor in self.toast = "Google-Anmeldung abgebrochen." }; return
            }
            Task { @MainActor in
                do { try await Store.shared.redeem(code: code); self.toast = "Angemeldet als \(Store.shared.user?.name ?? "")"; if !self.path.isEmpty { self.path.removeLast() } }
                catch { self.toast = error.localizedDescription }
            }
        }
        s.presentationContextProvider = ctxProvider
        s.prefersEphemeralWebBrowserSession = false
        authSession = s
        s.start()
    }
    #endif
}

#if os(iOS)
final class AuthContext: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }
}
#endif

@main
struct FF24App: App {
    @StateObject private var store = Store.shared
    @StateObject private var router = Router()
    @Environment(\.scenePhase) private var phase
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    #endif

    init() {
        URLCache.shared = URLCache(memoryCapacity: 80 << 20, diskCapacity: 400 << 20, diskPath: "ff24-images")   // Bilder
        RemoteCfg.refresh(); PlayerRules.refresh()   // Player-Maße/Zeiten vom Server (app-config.json)
        #if os(iOS)
        _ = Downloads.shared   // Hintergrund-Downloads nach Neustart wieder verbinden
        #endif
    }

    var body: some Scene {
        WindowGroup {
            GeometryReader { g in
                Root()
                    .environment(\.screenWidth, g.size.width)
            }
            .overlay(Curtain(router: router))
            .environmentObject(store)
            .environmentObject(router)
            .preferredColorScheme(.dark)
            .onChange(of: phase) { p in
                if p == .active { Task { await store.refresh() }; store.startLive() }   // zurück in der App: sofort abgleichen
                else if p == .background { store.stopLive() }
            }
            .onAppear { store.startLive() }
            .task { await DebugScreen.apply(store: store, router: router) }
            #if !FF24NEU
            .modifier(UpdateCheck())
            #endif
        }
    }
}

/// 2026-10-20: bei jedem Start prüfen, ob auf tv.filmfrei24.com eine neuere Version liegt
/// (app-version.json) -> "Weiter nutzen" oder "Update" (lädt direkt die neue IPA).
struct UpdateCheck: ViewModifier {
    @State private var newer: (name: String, url: String)?
    @State private var show = false
    func body(content: Content) -> some View {
        content
            .task {
                guard let u = URL(string: "https://tv.filmfrei24.com/app-version.json"),
                      let (d, _) = try? await URLSession.shared.data(from: u),
                      let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      // Apple TV hat eigene IPA/Version ("tvos"), sonst meldet es iPhone-Versionen
                      let k = o[{ () -> String in
                          #if os(tvOS)
                          return "tvos"
                          #else
                          return "ios"
                          #endif
                      }()] as? [String: Any],
                      let build = (k["build"] as? NSNumber)?.intValue else { return }
                let mine = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0
                if build > mine {
                    newer = ((k["name"] as? String) ?? "", (k["url"] as? String) ?? "https://tv.filmfrei24.com/ipa")
                    show = true
                }
            }
            .alert("Neue Version verfügbar", isPresented: $show) {
                #if os(tvOS)
                Button("OK", role: .cancel) {}
                #else
                Button("Weiter nutzen", role: .cancel) {}
                Button("Update") { if let n = newer, let u = URL(string: n.url) { UIApplication.shared.open(u) } }
                #endif
            } message: {
                #if os(tvOS)
                Text("FilmFrei24 \(newer?.name ?? "") ist da. Lade die neue Apple-TV-Version auf filmfrei24.com unter „App“ herunter und installiere sie wie beim ersten Mal.")
                #else
                Text("FilmFrei24 \(newer?.name ?? "") ist da. Lade die neue Version herunter und installiere sie wie beim ersten Mal (z. B. mit appdb).")
                #endif
            }
    }
}

struct Root: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    @ObservedObject private var rc = RemoteCfg.live   // Owner 2026-12-27: Server-Einstellungen wirken sofort
    // Startseite „Einloggen / Ohne Konto weiter“ nur beim allerersten Start ohne gespeicherte Anmeldung (Owner: nie kurz aufblitzen)
    @State private var welcome = !UserDefaults.standard.bool(forKey: "v5_welcome_seen")
        && !((UserDefaults.standard.array(forKey: "ff24_cookies") as? [[String: Any]]) ?? []).contains { ($0["Name"] as? String) == "ff24_remember" }

    var body: some View {
        #if os(tvOS) && FF24NEU
        // 2026-12-21: private Test-App „FF24 Neu“ (neu-tv/) – Oberfläche wie filmfrei24.com/neu/
        stack { NeuTVRoot() }
        .background(FF.bg.ignoresSafeArea())
        .overlay(SnowOverlay())
        .fullScreenCover(item: $router.shown) { PlayerView(req: $0) }
        .toast($router.toast)
        #elseif os(tvOS)
        // Fernseher: Reiter oben (tvOS-Standard), Detailseiten legen sich darüber
        // 2026-10-20: eigene Fernseh-Oberfläche (Prime-Aufbau im FF24-Design) statt System-Reitern
        stack {
            if TV6.on {
                // 2026-12-29 Owner: Apple-TV-App komplett neu nach Fotos + Website-TV-Ansicht (TV6.swift)
                TV6Root()
            } else if TV5.on {
                // 2026-12-26 Owner: neue Apple-TV-App im Look der Handy-App v5 (TV5.swift), noch nicht veröffentlicht
                TV5Root()
            } else if RemoteCfg.bool("ui.v4", true) {
                // 2026-12-24 Owner: Apple TV genau wie die neue Android-TV-Oberfläche (TV4.swift)
                TV4Root()
            } else {
            switch router.tab {
            case "filme": TVHome(kind: "filme")
            case "serien": TVHome(kind: "serien")
            case "merkliste": TVHome(kind: "merkliste")
            case "home": TVHome()
            default:
                VStack(spacing: 0) {
                    TVNav()
                    Group {
                        switch router.tab {
                        case "suche": SearchView()
                        case "kinder": KidsView()
                        case "wuensche": WishesView()
                        case "nachrichten": MessagesView()
                        case "support": SupportView()
                        default: AccountView()
                        }
                    }.padding(.top, 10)
                }
            }
            }
        }
        .background(FF.bg.ignoresSafeArea())
        .overlay(SnowOverlay())   // 2026-12-18 Weihnachts-Schnee (1.–31.12.), Player liegt darüber
        .fullScreenCover(item: $router.shown) { PlayerView(req: $0) }
        .toast($router.toast)
        .onOpenURL { u in Task { await router.deep(u) } }
        #else
        if RemoteCfg.bool("ui.v5", true) {
            // 2026-12-26 Owner: neue Oberfläche v5 (Aufbau der Vorlage, wie Android ui/v5)
            ZStack(alignment: .bottom) {
                stack { PhoneRoot5() }
                TabBar5()
                if let p = router.picker {
                    Picker5(options: p.options, sel: p.sel) { o in router.picker = nil; p.pick(o) } close: { router.picker = nil }
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)), removal: .opacity.combined(with: .scale(scale: 0.97)))).zIndex(5)
                }
                if let t = router.textSheet {
                    TextSheet5(sheet: t) { router.textSheet = nil }
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)), removal: .opacity.combined(with: .scale(scale: 0.97)))).zIndex(6)
                }
                if welcome && store.user == nil {
                    Login5(onSkip: { UserDefaults.standard.set(true, forKey: "v5_welcome_seen"); welcome = false },
                           onDone: { UserDefaults.standard.set(true, forKey: "v5_welcome_seen"); welcome = false }).transition(.opacity)
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.9), value: router.picker?.id)
            .animation(.spring(response: 0.32, dampingFraction: 0.9), value: router.textSheet?.id)
            .background(V5.bg.ignoresSafeArea())
            .overlay(SnowOverlay().allowsHitTesting(false))
            .fullScreenCover(item: $router.shown) { PlayerView(req: $0) }
            .sheet(item: $router.menuFor) { ContinueMenu(it: $0).presentationDetents([.height(260)]) }
            .toast($router.toast)
            .modifier(RemoteLayer5())   // Owner 2026-12-27: Pop-ups, Wartung, Server-Seiten ohne Update
            .onOpenURL { _ in }
        } else if RemoteCfg.bool("ui.v4", true) {
            // 2026-12-24 Owner: iPhone/iPad genau wie die neue Android-Handy-Oberfläche (Phone4.swift)
            stack { PhoneRoot4() }
            .background(P4.bg.ignoresSafeArea())
            .overlay(SnowOverlay())
            .fullScreenCover(item: $router.shown) { PlayerView(req: $0) }
            .toast($router.toast)
            .onOpenURL { _ in }
        } else {
        ZStack(alignment: .bottom) {
            stack {
                switch router.tab {
                case "wuensche": WishesView()
                case "kinder": KidsView()
                case "konto": AccountView()
                case "nachrichten": MessagesView()
                case "suche": SearchView()
                case "downloads": DownloadsView()
                default: HomeView()
                }
            }
            if !isLoginRoute { TabBar() }
            // 2026-10-29: Discord-Knopf unten rechts auf der Startseite (wie Website/Android)
            if !isLoginRoute && router.tab == "home" && router.path.isEmpty && !kids.on {
                HStack {
                    Spacer()
                    Button { router.browser(discordURL) } label: {
                        Image("Discord").renderingMode(.template).resizable().scaledToFit().frame(width: 26, height: 26)
                            .foregroundColor(.white).frame(width: 48, height: 48)
                            .background(Circle().fill(Color(red: 0x58/255, green: 0x65/255, blue: 0xF2/255)))
                            .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                    }
                    .accessibilityLabel("FilmFrei24 auf Discord")
                }
                .padding(.trailing, 16).padding(.bottom, 84)
            }
        }
        .background(FF.bg.ignoresSafeArea())
        .overlay(SnowOverlay())   // 2026-12-18 Weihnachts-Schnee (1.–31.12.), Player liegt darüber
        .fullScreenCover(item: $router.shown) { PlayerView(req: $0) }
        .sheet(item: $router.menuFor) { ContinueMenu(it: $0).presentationDetents([.height(260)]) }
        .toast($router.toast)
        .onOpenURL { _ in }   // filmfrei24://login läuft über ASWebAuthenticationSession
        }
        #endif
    }

    private var isLoginRoute: Bool { false }
    #if os(iOS)
    private var v5: Bool { RemoteCfg.bool("ui.v5", true) }
    #else
    private var v5: Bool { false }
    #endif

    @ViewBuilder
    private func stack<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        NavigationStack(path: $router.path) {
            c()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { r in
                    Group {
                        switch r {
                        #if FF24NEU
                        case .title(let k): NeuDetail(key: k)
                        #elseif os(iOS)
                        case .title(let k): v5 ? AnyView(Detail5(key: k)) : AnyView(DetailView(key: k))
                        #else
                        case .title(let k): TV6.on ? AnyView(Detail6TV(key: k)) : TV5.on ? AnyView(Detail5TV(key: k)) : AnyView(DetailView(key: k))
                        #endif
                        #if os(iOS)
                        case .list(let kind, let g, let s): v5 ? AnyView(Grid5(kind: kind, g: g, s: s)) : AnyView(ListView(kind: kind, g: g, s: s))
                        #else
                        case .list(let kind, let g, let s): ListView(kind: kind, g: g, s: s)
                        #endif
                        case .cont: ContinueView()
                        case .settings: SettingsView()
                        case .support: SupportView()
                        case .feedback: SupportView()
                        case .ticket(let id): TicketView(id: id)
                        case .iptv: IptvView()
                        case .forgot: ForgotView()
                        #if os(iOS)
                        case .login(let reg): v5 ? AnyView(Login5(register0: reg)) : AnyView(LoginView(register: reg))
                        case .mylist5: MyList5()
                        case .appsettings5: AppSettings5()
                        case .konto5: Konto5()
                        #else
                        case .login(let reg): LoginView(register: reg)
                        case .mylist5, .appsettings5, .konto5: EmptyView()
                        #endif
                        }
                    }
                    .toolbar(.hidden, for: .navigationBar)
                }
        }
        .background(FF.bg.ignoresSafeArea())
    }
}

let discordURL = "https://filmfrei24.com/discord"

#if os(iOS)
/// Schwebende Pille unten: Start, Wünsche, Konto, Nachrichten, Suche (wie Website-Handy).

struct TabBar: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    var body: some View {
        HStack(spacing: 0) {
            ForEach(["home", "wuensche", "konto", "downloads", "nachrichten", "suche"].filter { !kids.on || !Kids.blocked.contains($0) }, id: \.self) { t in
                let on = router.tab == t && router.path.isEmpty
                Button { router.switchTab(t) } label: {
                    ZStack(alignment: .topTrailing) {
                        Group {
                            switch t {
                            case "home": Image(systemName: "house")
                            case "wuensche": Image(systemName: "star")
                            case "konto": Avatar(user: store.user, size: 30)
                            case "nachrichten": Image(systemName: "bell")
                            case "downloads": Image(systemName: "arrow.down.to.line")
                            default: Image(systemName: "magnifyingglass")
                            }
                        }
                        .font(.system(size: 22, weight: .medium)).foregroundColor(on ? FF.blue : Color(hex: 0xE8EBEE))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(on ? Color(hex: 0x0B0F15) : .clear))
                        if t == "nachrichten" && store.unread > 0 {
                            Text(store.unread > 99 ? "99+" : "\(store.unread)").font(.system(size: 11, weight: .bold)).foregroundColor(.white)
                                .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17).background(Capsule().fill(FF.red)).offset(x: -16, y: 4)
                        }
                    }
                }.buttonStyle(PressStyle())
            }
        }
        .padding(.horizontal, 6).frame(height: 62)
        .background(Capsule().fill(Color(hex: 0x1E242C, alpha: 0.92)).background(.ultraThinMaterial, in: Capsule()))
        .overlay(Capsule().stroke(Color.white.opacity(0.08)))
        .shadow(color: .black.opacity(0.55), radius: 15, y: 8)
        .padding(.horizontal, 16).padding(.bottom, 10)
    }
}
#endif


/// Nur für automatische Bildschirmfotos im Simulator (GitHub-Workflow): -ff24screen <home|filme|serien|detail-film|detail-serie|login|konto|suche>
enum DebugScreen {
    @MainActor static func apply(store: Store, router: Router) async {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-ff24screen"), i + 1 < a.count else { return }
        let w = a[i + 1]
        for _ in 0..<60 where store.web.isEmpty { try? await Task.sleep(nanoseconds: 500_000_000) }
        switch w {
        case "filme", "serien", "konto", "suche", "wuensche", "downloads", "doku", "merkliste", "live": router.switchTab(w)
        case "login": router.go(.login(register: false))
        case "detail-film":
            if let it = store.web.top.first(where: { !$0.isSeries && store.web.trailers[$0.id] != nil }) ?? store.web.films.first { router.open(it) }
        case "detail-serie":
            if let it = store.web.top.first(where: { $0.isSeries }) ?? store.web.series.first { router.open(it) }
        // Player-Fotos: -ff24screen player-film|player-pause (Film) bzw. player-ende (Serie, springt in den Abspann)
        case "player-film", "player-pause", "player-menue", "player-tempo", "player-ut", "player-fsk":
            if let it = store.web.top.first(where: { !$0.isSeries }) ?? store.web.films.first { router.play = PlayRequest(type: "f", itemId: it.id, start: 300) }
        case "player-ende":
            if let it = store.web.top.first(where: { $0.isSeries }) ?? store.web.series.first { router.play = PlayRequest(type: "s", itemId: it.id, season: 1, ep: 1, start: 0) }
        default: break
        }
    }
}

/// Schwarzblende beim Öffnen/Schließen des Players (Drehen passiert dahinter)
struct Curtain: View {
    @ObservedObject var router: Router
    var body: some View {
        Color.black.ignoresSafeArea().opacity(router.curtain ? 1 : 0).allowsHitTesting(router.curtain)
    }
}
