import Foundation

/// Bridges the stored `SRSData` (what SwiftData/Firestore persist) and the
/// FSRS-6 scheduler. All scheduling decisions live in `FSRSScheduler`.
enum SRSEngine {

    typealias ResponseRating = ReviewRating

    // MARK: - Conversion

    /// Reads a word's stored state, converting old SM-2 data on the fly.
    static func memoryState(from data: SRSData, scheduler: FSRSScheduler) -> MemoryState {
        var m = MemoryState()
        m.phase = data.cardStatus.phase
        m.due = data.nextReviewDate ?? Date()
        m.scheduledDays = data.safeInterval
        m.reps = data.reps ?? data.safeCCA
        m.lapses = data.lapses ?? 0
        m.stability = data.stability
        m.difficulty = data.difficulty
        m.lastReview = data.lastReviewDate

        if m.stability == nil || m.difficulty == nil {
            switch m.phase {
            case .review, .relearning:
                // Legacy SM-2 card → estimate memory from ease + interval (Anki's method).
                let converted = scheduler.memoryFromSM2(easeFactor: data.safeEaseFactor,
                                                        intervalDays: max(1, data.safeInterval))
                m.stability = converted.stability
                m.difficulty = converted.difficulty
                if m.lastReview == nil {
                    m.lastReview = Calendar.current.date(byAdding: .day, value: -max(1, data.safeInterval),
                                                         to: m.due) ?? m.due
                }
            case .new, .learning:
                // No memory yet; the next rating initialises it.
                m.stability = nil
                m.difficulty = nil
            }
        }
        return m
    }

    /// Writes a scheduler state back into the persisted struct.
    static func apply(_ m: MemoryState, rating: ReviewRating?, to data: inout SRSData) {
        data.cardStatus = CardStatus(phase: m.phase)
        data.nextReviewDate = m.due
        data.interval = m.scheduledDays
        data.stability = m.stability
        data.difficulty = m.difficulty
        data.lastReviewDate = m.lastReview
        data.reps = m.reps
        data.lapses = m.lapses
        if let rating {
            data.lastRating = rating.rawValue
            data.consecutiveCorrectAnswers = rating == .again ? 0 : data.safeCCA + 1
        }
    }

    // MARK: - Reviewing

    static func processReview(
        currentData: SRSData,
        rating: ReviewRating,
        reviewedAt: Date = Date(),
        scheduler: FSRSScheduler = StudySettings.scheduler
    ) -> ReviewResult {
        let before = memoryState(from: currentData, scheduler: scheduler)
        let after = scheduler.review(before, rating: rating, at: reviewedAt)

        var newData = currentData
        apply(after, rating: rating, to: &newData)

        let wasLearning: Bool = {
            switch before.phase { case .review: return false; default: return true }
        }()
        let didLapse: Bool = {
            if case .review = before.phase, rating == .again { return true }
            return false
        }()
        let elapsed = before.lastReview.map { scheduler.studyDay.daysBetween($0, reviewedAt) } ?? 0

        return ReviewResult(
            updatedData: newData,
            previousInterval: currentData.safeInterval,
            scheduledIntervalDays: after.scheduledDays,
            rating: rating,
            reviewedAt: reviewedAt,
            didGraduate: wasLearning && after.phase == .review,
            didLapse: didLapse,
            elapsedDays: elapsed,
            wasNew: before.phase == .new
        )
    }

    // MARK: - Read-only helpers for the UI

    /// Labels for the four buttons: ["again": "1m", "good": "3d", …],
    /// or with `long: true` ["again": "1 min", "good": "3 days", …].
    static func intervalLabels(for data: SRSData, at now: Date = Date(),
                               scheduler: FSRSScheduler = StudySettings.scheduler,
                               long: Bool = false) -> [ReviewRating: String] {
        let state = memoryState(from: data, scheduler: scheduler)
        var labels: [ReviewRating: String] = [:]
        for (rating, next) in scheduler.preview(state, at: now) {
            labels[rating] = formatInterval(from: now, to: next.due, days: next.scheduledDays, long: long)
        }
        return labels
    }

    static func formatInterval(from now: Date, to due: Date, days: Int, long: Bool = false) -> String {
        if days <= 0 {
            let minutes = max(1, Int((due.timeIntervalSince(now) / 60).rounded()))
            if minutes < 60 { return long ? "\(minutes) min" : "\(minutes)m" }
            return long ? "\(minutes / 60) h" : "\(minutes / 60)h"
        }
        switch days {
        case ..<30:
            if long { return days == 1 ? "1 day" : "\(days) days" }
            return "\(days)d"
        case ..<365:
            let months = Double(days) / 30.4
            let value = months < 10 ? String(format: "%.1f", months) : "\(Int(months.rounded()))"
            return long ? "\(value) mo" : "\(value)mo"
        default:
            let value = String(format: "%.1f", Double(days) / 365.0)
            return long ? "\(value) yr" : "\(value)y"
        }
    }

    /// Current recall probability (0…1). New words return nil.
    static func retrievability(of data: SRSData, at now: Date = Date(),
                               scheduler: FSRSScheduler = StudySettings.scheduler) -> Double? {
        if data.isNew { return nil }
        let state = memoryState(from: data, scheduler: scheduler)
        guard state.stability != nil else { return nil }
        return scheduler.retrievability(of: state, at: now)
    }

    static func isDue(_ data: SRSData, at now: Date = Date()) -> Bool {
        if data.isNew { return false }
        return (data.nextReviewDate ?? now) <= now
    }
}
