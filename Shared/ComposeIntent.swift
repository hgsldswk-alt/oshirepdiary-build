import AppIntents
import Foundation

enum ComposeDestination: String, AppEnum {
    case compose
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Compose"
    static let caseDisplayRepresentations: [ComposeDestination: DisplayRepresentation] = [.compose: "Compose"]
}

struct OpenCompose: OpenIntent {
    static let title: LocalizedStringResource = "Write a note"
    static let openAppWhenRun = true
    @Parameter(title: "Destination") var target: ComposeDestination
    init() { target = .compose }
    init(_ d: ComposeDestination) { target = d }
    @MainActor func perform() async throws -> some IntentResult {
        UserDefaults(suiteName: WidgetFeed.groupID)?.set(Date().timeIntervalSince1970, forKey: "compose.requested")
        return .result()
    }
}
