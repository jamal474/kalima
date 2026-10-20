import Foundation

/// User-tunable study settings, stored in UserDefaults so SettingsView can bind
/// to them with @AppStorage using the same keys.
enum StudySettings {
    enum Key {
        static let newPerDay       = "study.newPerDay"
        static let retention       = "study.desiredRetention"
        static let dayStartHour    = "study.dayStartHour"
        static let weeklyGoalDays  = "study.weeklyGoalDays"
        static let leechThreshold  = "study.leechThreshold"
        static let hindiMnemonics  = "mnemonic.allowHindiUrdu"
        static let expiryReminder  = "signing.expiryReminder"
        /// GRE test date as seconds since 1970 (0 = not set).
        static let testDate        = "gre.testDate"
        static let targetWords     = "gre.targetWords"
    }

    static let defaultNewPerDay = 15
    static let defaultRetention = 0.90
    static let defaultDayStartHour = 4
    static let defaultWeeklyGoalDays = 6
    static let defaultLeechThreshold = 4
    static let defaultTargetWords = 800

    private static var store: UserDefaults { .standard }

    static var newPerDay: Int {
        (store.object(forKey: Key.newPerDay) as? Int) ?? defaultNewPerDay
    }
    static var desiredRetention: Double {
        let value = (store.object(forKey: Key.retention) as? Double) ?? defaultRetention
        return min(max(value, 0.75), 0.97)
    }
    static var dayStartHour: Int {
        (store.object(forKey: Key.dayStartHour) as? Int) ?? defaultDayStartHour
    }
    static var weeklyGoalDays: Int {
        (store.object(forKey: Key.weeklyGoalDays) as? Int) ?? defaultWeeklyGoalDays
    }
    /// A word forgotten this many times after being learned is tagged "leech"
    /// and flagged for a better mnemonic.
    static var leechThreshold: Int {
        (store.object(forKey: Key.leechThreshold) as? Int) ?? defaultLeechThreshold
    }
    static var allowHindiUrduMnemonics: Bool {
        store.bool(forKey: Key.hindiMnemonics)
    }

    static var studyDay: StudyDay { StudyDay(dayStartHour: dayStartHour) }

    // MARK: GRE goal

    static var testDate: Date? {
        let t = store.double(forKey: Key.testDate)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    static var targetWords: Int {
        (store.object(forKey: Key.targetWords) as? Int) ?? defaultTargetWords
    }
    /// Whole study days until the test (nil if unset or past).
    static var daysUntilTest: Int? {
        guard let date = testDate else { return nil }
        let days = studyDay.daysBetween(Date(), date)
        return days > 0 ? days : nil
    }

    /// The scheduler configured with the user's current settings.
    static var scheduler: FSRSScheduler {
        var s = FSRSScheduler()
        s.desiredRetention = desiredRetention
        s.studyDay = studyDay
        // Never schedule a word past test day: everything gets one more look before the GRE.
        if let days = daysUntilTest { s.maximumInterval = max(2, days) }
        return s
    }

    /// New words per day needed to reach the target with two weeks of pure
    /// review left before the test. nil without a test date.
    static func requiredNewPerDay(startedWords: Int) -> Int? {
        guard let days = daysUntilTest else { return nil }
        let remaining = max(0, targetWords - startedWords)
        let learningDays = max(1, days - 14)
        return Int((Double(remaining) / Double(learningDays)).rounded(.up))
    }
}
