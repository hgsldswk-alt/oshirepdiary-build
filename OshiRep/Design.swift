import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
    static let coral = Color(hex: 0xFF6F61)
    static let coralDeep = Color(hex: 0xD9503F)
    static let coralInk = Color(hex: 0xC2412F)
    static let coralSoft = Color(hex: 0xFFE3DE)
    static let cream = Color(hex: 0xFFF4EA)
    static let ink = Color(hex: 0x2B2B33)
    static let butter = Color(hex: 0xFFD66B)
    static let butterSoft = Color(hex: 0xFFF7DD)
    static let mute = Color(hex: 0x9A857B)
    static let line = Color(hex: 0xF1DCCD)
    static let heart = Color(hex: 0xE5484D)
}

enum Theme: String, CaseIterable, Codable {
    case coral, mint, grape, peach, cocoa, night
    var accent: Color {
        switch self {
        case .coral: return .coral
        case .mint: return Color(hex: 0x2FB59A)
        case .grape: return Color(hex: 0x8E5CC8)
        case .peach: return Color(hex: 0xF29A4A)
        case .cocoa: return Color(hex: 0x9B6A4E)
        case .night: return Color(hex: 0xE0607E)
        }
    }
    var name: String { L.t("theme.\(rawValue)") }
}

struct CardStyle: ViewModifier {
    var fill: Color = .white
    var shadow: Color = .line
    func body(content: Content) -> some View {
        content.padding(.horizontal, 14).padding(.vertical, 12)
            .background(fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: shadow, radius: 0, y: 3)
    }
}

extension View {
    func card(_ fill: Color = .white, shadow: Color = .line) -> some View { modifier(CardStyle(fill: fill, shadow: shadow)) }
    func rowStyle() -> some View {
        padding(.horizontal, 14).frame(minHeight: 48)
            .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .line, radius: 0, y: 2)
    }
}

struct BigButton: View {
    let title: String
    var filled = true
    var id: String
    let action: () -> Void
    @Environment(\.accent) private var accent
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 18, weight: .heavy)).frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(filled ? .white : Color.coralInk)
                .background(filled ? accent : .white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: filled ? Color.coralDeep : Color(hex: 0xEBD5C6), radius: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct RoundIcon: View {
    let system: String
    let id: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ink)
                .frame(width: 44, height: 44).background(.white, in: Circle()).shadow(color: .black.opacity(0.08), radius: 3, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct ScreenHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack {
            Text(title).font(.system(size: 26, weight: .heavy)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            trailing
        }
        .frame(minHeight: 44)
    }
}

struct Art: View {
    let name: String
    var size: CGFloat = 120
    var body: some View {
        Image(name).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct Avatar: View {
    let oshi: Oshi?
    var size: CGFloat = 40
    var me = false
    @EnvironmentObject var store: DiaryStore
    var body: some View {
        Group {
            if me { Image("me").resizable().scaledToFill() }
            else if let o = oshi, let img = store.avatarImage(o) { Image(uiImage: img).resizable().scaledToFill() }
            else { Image(oshi?.preset ?? "oshi_a").resizable().scaledToFill() }
        }
        .frame(width: size, height: size).background(Color.coralSoft).clipShape(Circle())
        .overlay(Circle().stroke(me ? Color.clear : Color.butter, lineWidth: me ? 0 : 2))
        .accessibilityHidden(true)
    }
}

private struct AccentKey: EnvironmentKey { static let defaultValue = Color.coral }
extension EnvironmentValues {
    var accent: Color { get { self[AccentKey.self] } set { self[AccentKey.self] = newValue } }
}

struct Toast: View {
    let text: String
    var action: String?
    var id = "toast"
    var onAction: () -> Void = {}
    var body: some View {
        HStack(spacing: 10) {
            Text(text).font(.system(size: 15, weight: .bold)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let action {
                Button(action, action: onAction).font(.system(size: 15, weight: .heavy)).foregroundStyle(Color.butter)
                    .accessibilityIdentifier(id + ".action")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(Color.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}
