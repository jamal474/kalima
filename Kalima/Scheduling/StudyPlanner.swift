import Foundation
import SwiftData

/// Shared "what's on today's plate" logic for the dashboard and the session.
enum StudyPlanner {

    struct Counts {
        var new = 0
        var learning = 0
        var review = 0
        var total: Int { new + learning + review }

        /// Rough time estimate: reviews ~10 s, learning ~8 s, new words ~35 s
        /// (first look + two learning steps).
        var estimatedMinutes: Int {
            let seconds = review * 10 + learning * 8 + new * 35
            return max(1, Int((Double(seconds) / 60.0).rounded(.up)))
        }
    }

    /// Learning cards due within this window are shown when nothing else is left.
    static let learnAhead: TimeInterval = 20 * 60

    static func newIntroduced(onDayKey key: String, context: ModelContext) -> Int {
        let descriptor = FetchDescriptor<ReviewLog>(
            predicate: #Predicate<ReviewLog> { log in
                log.studyDayKey == key && log.wasNew == true
            }
        )
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    static func remainingNewQuota(context: ModelContext, now: Date = Date()) -> Int {
        let key = StudySettings.studyDay.key(for: now)
        return max(0, StudySettings.newPerDay - newIntroduced(onDayKey: key, context: context))
    }

    static func counts(words: [Word], newQuota: Int, now: Date = Date()) -> Counts {
        var c = Counts()
        var newAvailable = 0
        for word in words {
            let due = word.srsData.nextReviewDate ?? now
            switch word.srsData.cardStatus {
            case .new:
                newAvailable += 1
            case .learning, .relearning:
                if due <= now.addingTimeInterval(learnAhead) { c.learning += 1 }
            case .review:
                if due <= now { c.review += 1 }
            }
        }
        c.new = min(newQuota, newAvailable)
        return c
    }

    static func newWordsWaiting(_ words: [Word]) -> Int {
        words.filter { $0.srsData.isNew }.count
    }

    /// Reviews due on each of the next `days` study days (today first, including overdue).
    static func forecast(words: [Word], days: Int = 7, now: Date = Date()) -> [(date: Date, count: Int)] {
        let studyDay = StudySettings.studyDay
        let todayStart = studyDay.start(of: now)
        var buckets = Array(repeating: 0, count: days)
        for word in words {
            guard !word.srsData.isNew, let due = word.srsData.nextReviewDate else { continue }
            let offset = max(0, studyDay.daysBetween(todayStart, due))
            if offset < days { buckets[offset] += 1 }
        }
        return (0..<days).map { i in
            (date: studyDay.due(addingDays: i, to: now), count: buckets[i])
        }
    }

    /// Hardest words first.
    static func hardWords(_ words: [Word], limit: Int = 20) -> [Word] {
        words.filter { $0.isHard }
            .sorted { a, b in
                if a.hardness != b.hardness { return a.hardness > b.hardness }
                return (a.srsData.lastReviewDate ?? .distantPast) > (b.srsData.lastReviewDate ?? .distantPast)
            }
            .prefix(limit)
            .map { $0 }
    }
}

/// Stats derived from the review log, refreshed when the dashboard appears.
struct DashboardStats {
    var reviewsToday = 0
    var studiedDayKeysThisWeek: Set<String> = []
    var weekDayKeys: [String] = []          // Mon…Sun keys of the current week
    var weekDayLabels: [String] = []
    var todayKey = ""
    var retention30d: Double? = nil         // share of review-phase cards not forgotten
    var streak = 0                          // consecutive studied days, allowing 1 rest day per week

    static func load(context: ModelContext, now: Date = Date()) -> DashboardStats {
        var stats = DashboardStats()
        let studyDay = StudySettings.studyDay
        stats.todayKey = studyDay.key(for: now)

        let since = Calendar.current.date(byAdding: .day, value: -60, to: now) ?? now
        let descriptor = FetchDescriptor<ReviewLog>(
            predicate: #Predicate<ReviewLog> { $0.reviewedAt >= since },
            sortBy: [SortDescriptor(\.reviewedAt, order: .reverse)]
        )
        let logs = (try? context.fetch(descriptor)) ?? []

        let studiedKeys = Set(logs.map(\.studyDayKey))
        stats.reviewsToday = logs.filter { $0.studyDayKey == stats.todayKey }.count

        // Current week, Monday first.
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        let todayStart = studyDay.start(of: now)
        let weekday = cal.component(.weekday, from: todayStart)   // 1 = Sunday
        let daysFromMonday = (weekday + 5) % 7
        let symbols = ["M", "T", "W", "T", "F", "S", "S"]
        for i in 0..<7 {
            let day = studyDay.due(addingDays: i - daysFromMonday, to: now)
            stats.weekDayKeys.append(studyDay.key(for: day.addingTimeInterval(3600)))
            stats.weekDayLabels.append(symbols[i])
        }
        stats.studiedDayKeysThisWeek = studiedKeys.intersection(stats.weekDayKeys)

        // Retention on cards that were already learned (true recall, not first exposure).
        let monthAgo = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
        let recallLogs = logs.filter { $0.reviewedAt >= monthAgo && $0.phaseBefore == "review" }
        if recallLogs.count >= 10 {
            let remembered = recallLogs.filter { $0.rating != ReviewRating.again.rawValue }.count
            stats.retention30d = Double(remembered) / Double(recallLogs.count)
        }

        // Streak: walk back day by day; one missed day per 7 is forgiven (your catch-up day).
        var streak = 0
        var restUsedInWindow = 0
        var windowLength = 0
        var offset = studiedKeys.contains(stats.todayKey) ? 0 : 1
        while offset < 60 {
            let key = studyDay.key(for: studyDay.due(addingDays: -offset, to: now).addingTimeInterval(3600))
            if studiedKeys.contains(key) {
                streak += 1
            } else if restUsedInWindow == 0 {
                restUsedInWindow = 1
            } else {
                break
            }
            windowLength += 1
            if windowLength == 7 { windowLength = 0; restUsedInWindow = 0 }
            offset += 1
        }
        stats.streak = streak
        return stats
    }
}
