import AppIntents
import WidgetKit

/// Widget settings (long-press the widget → Edit Widget).
struct HardWordsConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Hard Words"
    static let description = IntentDescription("Keeps the words you find hardest in front of you.")

    /// Quiz mode hides the meaning until you tap Reveal — active recall beats re-reading.
    @Parameter(title: "Quiz mode (hide meaning)", default: false)
    var quizMode: Bool

    init() {}
}

/// "Next" button: move to the next hard word now.
struct NextHardWordIntent: AppIntent {
    static let title: LocalizedStringResource = "Next hard word"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        WidgetStore.offset += 1
        WidgetStore.revealedID = nil
        return .result()
    }
}

/// "Reveal" button in quiz mode.
struct RevealHardWordIntent: AppIntent {
    static let title: LocalizedStringResource = "Reveal meaning"
    static let isDiscoverable = false

    @Parameter(title: "Word ID")
    var wordID: String

    init() {}

    init(wordID: String) {
        self.wordID = wordID
    }

    func perform() async throws -> some IntentResult {
        WidgetStore.revealedID = WidgetStore.revealedID == wordID ? nil : wordID
        return .result()
    }
}
