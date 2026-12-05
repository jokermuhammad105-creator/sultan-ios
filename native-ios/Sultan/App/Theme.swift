import SwiftUI

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255,
                  opacity: 1)
    }
}

/// Same palette as the web app's default "pink" theme.
enum T {
    static let bg = Color(hex: "#FFF7FA")
    static let surface = Color.white
    static let soft = Color(hex: "#FFE4EE")
    static let line = Color(hex: "#F6E1EA")
    static let fg = Color(hex: "#2A1520")
    static let muted = Color(hex: "#8B7280")
    static let plum = Color(hex: "#F7A6C3")
    static let rose = Color(hex: "#FFC9DB")
    static let pinkText = Color(hex: "#C2185B")
    static let onPlum = Color(hex: "#3B1626")
    static let ok = Color(hex: "#2E8B5E")
    static let danger = Color(hex: "#C2343A")
    static let rLg: CGFloat = 22
    static let rMd: CGFloat = 16
    static let rSm: CGFloat = 12
}

struct PanelStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(T.surface)
            .clipShape(RoundedRectangle(cornerRadius: T.rLg, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: T.rLg, style: .continuous).stroke(T.line, lineWidth: 1))
            .shadow(color: T.plum.opacity(0.18), radius: 14, x: 0, y: 8)
    }
}
extension View { func panel() -> some View { modifier(PanelStyle()) } }

struct PillButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(filled ? T.onPlum : T.pinkText)
            .padding(.vertical, 13).padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background(filled ? T.plum : T.soft)
            .clipShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25), value: configuration.isPressed)
    }
}

/// Price formatting like the web app's money(): Western digits, thousands separators, "د.ع".
enum Money {
    static func fmt(_ n: Double, currency: String = "د.ع") -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        let s = f.string(from: NSNumber(value: n)) ?? "\(n)"
        let c = currency.trimmingCharacters(in: .whitespaces)
        return c == "$" ? "$" + s : s + " " + c
    }
}
