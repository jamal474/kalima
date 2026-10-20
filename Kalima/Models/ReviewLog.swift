import Foundation
import SwiftData

/// One row per rating. Powers today's counts, the weekly rhythm, retention
/// stats and (later) personal FSRS parameter optimisation. Local only.
@Model
final class ReviewLog {
    @Attribute(.unique) var id: UUID
    var wordID: UUID
    var term: String
    var rating: Int
    var reviewedAt: Date
    /// "2026-10-20" — the study day (4 AM rollover) the review belongs to.
    var studyDayKey: String
    /// CardStatus.firestoreValue before the review.
    var phaseBefore: String
    var wasNew: Bool
    var elapsedDays: Int
    var scheduledDays: Int
    var stability: Double
    var difficulty: Double
    var durationMs: Int

    init(wordID: UUID, term: String, rating: Int, reviewedAt: Date, studyDayKey: String,
         phaseBefore: String, wasNew: Bool, elapsedDays: Int, scheduledDays: Int,
         stability: Double, difficulty: Double, durationMs: Int) {
        self.id = UUID()
        self.wordID = wordID
        self.term = term
        self.rating = rating
        self.reviewedAt = reviewedAt
        self.studyDayKey = studyDayKey
        self.phaseBefore = phaseBefore
        self.wasNew = wasNew
        self.elapsedDays = elapsedDays
        self.scheduledDays = scheduledDays
        self.stability = stability
        self.difficulty = difficulty
        self.durationMs = durationMs
    }
}
