import TVServices

// Apple-TV-Startbildschirm (Top Shelf) für „FF24 Neu“, 2026-12-21: wie Netflix eine Reihe „Top 10 in Deutschland“
// mit großen 16:9-Bildern, das Titel-Logo steckt im Bild (Server setzt es ein: /api/topshelf_img.php).
// Auswahl springt in die App (ff24neu://title/<key> bzw. ff24neu://play/<key>, verarbeitet in Router.deep).
final class ContentProvider: TVTopShelfContentProvider {
    private let base = "https://filmfrei24.com"

    override func loadTopShelfContent() async -> TVTopShelfContent? {
        guard let url = URL(string: base + "/beta/api.php?q=catalog&part=core"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var by: [String: [String: Any]] = [:]
        for (k, t) in [("films", "f"), ("series", "s")] {
            for x in (o[k] as? [[String: Any]]) ?? [] { if let id = x["id"] as? String { by[t + ":" + id] = x } }
        }
        var keys = (o["top10"] as? [String]) ?? []
        if keys.isEmpty {   // Rückfall: neueste Filme
            keys = ((o["films"] as? [[String: Any]]) ?? []).sorted { ($0["added"] as? String ?? "") > ($1["added"] as? String ?? "") }
                .prefix(10).compactMap { ($0["id"] as? String).map { "f:" + $0 } }
        }
        var items: [TVTopShelfSectionedItem] = []
        for key in keys.prefix(10) {
            guard let x = by[key], let title = x["title"] as? String else { continue }
            let it = TVTopShelfSectionedItem(identifier: key)
            it.title = title
            it.imageShape = .hdtv
            if let img = image(x) {
                it.setImageURL(img, for: .screenScale1x)
                it.setImageURL(img, for: .screenScale2x)
            }
            let enc = key.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? key
            if let u = URL(string: "ff24neu://title/" + enc) { it.displayAction = TVTopShelfAction(url: u) }
            if let u = URL(string: "ff24neu://play/" + enc) { it.playAction = TVTopShelfAction(url: u) }
            items.append(it)
        }
        guard !items.isEmpty else { return nil }
        let sec = TVTopShelfItemCollection(items: items)
        sec.title = "Top 10 in Deutschland"
        return TVTopShelfSectionedContent(sections: [sec])
    }

    /// Bild mit eingesetztem Logo vom Server; ohne TMDB-Pfade das reine Hintergrundbild.
    private func image(_ x: [String: Any]) -> URL? {
        let b = path(x["hero"] as? String ?? "") ?? path(x["card"] as? String ?? "")
        guard let b else { return raw(x["hero"] as? String ?? "") ?? raw(x["card"] as? String ?? "") }
        var c = URLComponents(string: base + "/api/topshelf_img.php")!
        c.queryItems = [URLQueryItem(name: "b", value: b), URLQueryItem(name: "l", value: path(x["logo"] as? String ?? "") ?? "")]
        return c.url
    }

    /// "~w1280/abc.jpg|780" -> "/abc.jpg"
    private func path(_ v: String) -> String? {
        guard v.hasPrefix("~"), let i = v.lastIndex(of: "|"), let s = v.firstIndex(of: "/"), s < i else { return nil }
        return String(v[s..<i])
    }
    private func raw(_ v: String) -> URL? { v.isEmpty || v.hasPrefix("~") ? nil : URL(string: v.hasPrefix("/") ? base + v : v) }
}
