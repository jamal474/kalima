import Foundation

struct ReviewResult {
    let updatedData: SRSData

    let previousInterval: Int

    let scheduledIntervalDays: Int

    let rating: ReviewRating

    let reviewedAt: Date

    /// Moved from learning/relearning into the review queue.
    let didGraduate: Bool

    /// Forgotten after having been learned.
    let didLapse: Bool

    /// Days since the previous review (study days).
    let elapsedDays: Int

    let wasNew: Bool
}
