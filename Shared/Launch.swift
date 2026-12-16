import Foundation

enum Launch {
    static let freePeriod = false

    static var arguments: [String] { ProcessInfo.processInfo.arguments }
    static func has(_ flag: String) -> Bool { arguments.contains(flag) }

    static var uiTesting: Bool {
        #if DEBUG
        return has("-ui-testing")
        #else
        return false
        #endif
    }
    static var seed: Bool { uiTesting && has("-seed") }
    static var reset: Bool { uiTesting && has("-reset") }
    static var proForTests: Bool { uiTesting && has("-pro") }
    static var screenshots: Bool { uiTesting && has("-store-shots") }
    static var forceCanned: Bool { uiTesting && has("-no-ai") }
}

private final class BundleToken {}

enum L {
    static let bundle = Bundle(for: BundleToken.self)
    static func t(_ key: String) -> String { NSLocalizedString(key, bundle: bundle, comment: "") }
    static func f(_ key: String, _ values: CVarArg...) -> String {
        String(format: t(key), locale: Locale.current, arguments: values)
    }
    static var isJapanese: Bool { (Locale.preferredLanguages.first ?? "en").hasPrefix("ja") }
    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    static func monthTitle(_ date: Date) -> String { date.formatted(.dateTime.year().month(.wide)) }
}

struct WidgetFeed: Codable, Equatable {
    var recent: [String]
    var monthCount: Int
    var updated: Date

    static let groupID = "group.com.hgsldswk.oshirepdiary"
    static let key = "widget.feed"

    static func load() -> WidgetFeed {
        guard let d = UserDefaults(suiteName: groupID)?.data(forKey: key),
              let f = try? JSONDecoder().decode(WidgetFeed.self, from: d) else {
            return WidgetFeed(recent: [], monthCount: 0, updated: .distantPast)
        }
        return f
    }
    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults(suiteName: Self.groupID)?.set(d, forKey: Self.key) }
    }
}
