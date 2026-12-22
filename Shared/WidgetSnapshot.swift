import Foundation

// Compiled into BOTH the app and the widget extension (the `Shared` folder is
// a member of both targets). The app writes a small JSON snapshot into the
// App Group container; the widget only ever reads it.

nonisolated enum KalimaShared {
    /// The group shared by the app and the widget, taken from the signing profile
    /// because it differs per copy (see `EmbeddedProfile.appGroups`). The simulator
    /// has no profile, so there it's the default from Config/Kalima.xcconfig.
    static let appGroupID: String = EmbeddedProfile.appGroups.first ?? {
        let bundleID = Bundle.main.bundleIdentifier ?? "sh.sabo.kalima"
        return "group." + bundleID.replacingOccurrences(of: ".KalimaWidgetExtension", with: "")
    }()
    static let snapshotFileName = "widget-snapshot.json"
    static let widgetKind = "HardWordsWidget"

    /// kalima://word/<uuid> opens a word; kalima://review starts a session.
    static func wordURL(_ id: UUID) -> URL { URL(string: "kalima://word/\(id.uuidString)")! }
    static let reviewURL = URL(string: "kalima://review")!
}

nonisolated struct WidgetWord: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var term: String
    var partOfSpeech: String
    var meaning: String
    /// The best mnemonic, if any.
    var hint: String?
    /// "bene (well) + vol (wish)"
    var roots: String?
    var lapses: Int
}

nonisolated struct WidgetSnapshot: Codable, Sendable {
    var generatedAt: Date
    var dueCount: Int
    var hardWords: [WidgetWord]
}

nonisolated enum WidgetStore {
    private static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KalimaShared.appGroupID)
    }
    private static var defaults: UserDefaults? { UserDefaults(suiteName: KalimaShared.appGroupID) }

    /// False when the App Group isn't set up (e.g. the capability was removed).
    static var isAvailable: Bool { containerURL != nil }

    static func read() -> WidgetSnapshot? {
        guard let url = containerURL?.appendingPathComponent(KalimaShared.snapshotFileName),
              let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let url = containerURL?.appendingPathComponent(KalimaShared.snapshotFileName) else { return false }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    /// How far the user has tapped "Next" (added to the time-based rotation).
    static var offset: Int {
        get { defaults?.integer(forKey: "widget.offset") ?? 0 }
        set { defaults?.set(newValue, forKey: "widget.offset") }
    }

    /// In quiz mode, the word whose meaning is currently revealed.
    static var revealedID: String? {
        get { defaults?.string(forKey: "widget.revealedID") }
        set { defaults?.set(newValue, forKey: "widget.revealedID") }
    }
}
