import SwiftUI

enum Theme {
    static let accent = Color(red: 0.66, green: 0.33, blue: 0.97)
    static let bg = LinearGradient(colors: [Color(red: 0.05, green: 0.04, blue: 0.10), Color(red: 0.09, green: 0.05, blue: 0.16)], startPoint: .top, endPoint: .bottom)
}

/// Liquid Glass ab iOS 26, darunter Material – gleiche Optik, keine Abhängigkeit vom SDK-Stand zur Laufzeit.
struct Glass: ViewModifier {
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(.white.opacity(0.12), lineWidth: 0.6))
        }
    }
}

extension View {
    func glass(_ r: CGFloat = 22) -> some View { modifier(Glass(radius: r)) }
    func card() -> some View { padding(16).frame(maxWidth: .infinity, alignment: .leading).glass() }
}

struct BigButton: View {
    let title: String
    let icon: String
    var busy = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if busy { ProgressView().tint(.white) } else { Image(systemName: icon) }
                Text(title).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity).frame(height: 54)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [Theme.accent, Color(red: 0.45, green: 0.2, blue: 0.9)], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

func zeit(_ s: Double) -> String {
    let t = Int(s.rounded())
    return t >= 60 ? "\(t / 60) Min. \(t % 60) s" : "\(t) s"
}
