import Foundation
import SwiftData

/// One-time, idempotent data upgrades run at launch.
enum LegacyMigration {

    static func run(context: ModelContext) {
        let words = (try? context.fetch(FetchDescriptor<Word>())) ?? []
        let scheduler = StudySettings.scheduler
        var changed = false

        for word in words {
            // v1 stored dictionary stems in `synonyms`; move them to `forms`.
            if word.forms == nil {
                word.forms = word.synonyms
                word.synonyms = []
                word.touch()
                changed = true
            }

            // v1 used SM-2; give learned cards an FSRS memory state so stats,
            // ordering and the widget work immediately.
            if word.srsData.stability == nil {
                switch word.srsData.cardStatus {
                case .review, .relearning:
                    let m = SRSEngine.memoryState(from: word.srsData, scheduler: scheduler)
                    var data = word.srsData
                    data.stability = m.stability
                    data.difficulty = m.difficulty
                    data.lastReviewDate = m.lastReview
                    data.reps = m.reps
                    data.lapses = m.lapses
                    word.srsData = data
                    changed = true
                default:
                    break
                }
            }
        }

        if changed {
            do { try context.save() } catch { print("LegacyMigration save failed: \(error)") }
        }
    }
}
