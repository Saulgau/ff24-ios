import Foundation

/// Fehler- und Ablaufprotokoll innerhalb der App (Einstellungen → Protokoll).
/// Wird in Documents/protokoll.txt mitgeschrieben, damit es auch nach einem Absturz noch lesbar ist.
final class AppLog: ObservableObject {
    static let shared = AppLog()
    @Published private(set) var lines: [String] = []
    private let url: URL
    private let q = DispatchQueue(label: "bildki.log")
    private let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "dd.MM. HH:mm:ss"; return f }()

    private init() {
        url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("protokoll.txt")
        if let s = try? String(contentsOf: url, encoding: .utf8) {
            lines = Array(s.split(separator: "\n").map(String.init).suffix(400))
        }
    }

    func add(_ text: String) {
        let line = "\(fmt.string(from: Date()))  \(text)"
        DispatchQueue.main.async { self.lines.append(line); if self.lines.count > 400 { self.lines.removeFirst(self.lines.count - 400) } }
        q.async {
            let data = Data((line + "\n").utf8)
            if let h = try? FileHandle(forWritingTo: self.url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
            else { try? data.write(to: self.url) }
        }
    }

    func clear() {
        lines = []
        q.async { try? FileManager.default.removeItem(at: self.url) }
    }

    var text: String { lines.joined(separator: "\n") }
}

func log(_ s: String) { AppLog.shared.add(s) }
