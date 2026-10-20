import Foundation
import SwiftData
import WidgetKit

/// Pushes the current hard words to the widget. Cheap; call after anything
/// that changes progress (end of session, add/delete, app going to background).
enum WidgetPublisher {

    static func publish(context: ModelContext) {
        let words = (try? context.fetch(FetchDescriptor<Word>())) ?? []

        var picked = StudyPlanner.hardWords(words, limit: 20)
        // Early on there may be few "hard" words — top up with the shakiest learned ones.
        if picked.count < 5 {
            let ids = Set(picked.map(\.id))
            let extra = words
                .filter { !$0.srsData.isNew && !ids.contains($0.id) }
                .sorted { $0.hardness > $1.hardness }
                .prefix(5 - picked.count)
            picked.append(contentsOf: extra)
        }

        let quota = StudyPlanner.remainingNewQuota(context: context)
        let due = StudyPlanner.counts(words: words, newQuota: quota).total

        let snapshot = WidgetSnapshot(
            generatedAt: Date(),
            dueCount: due,
            hardWords: picked.map { word in
                WidgetWord(
                    id: word.id,
                    term: word.term,
                    partOfSpeech: word.partOfSpeech,
                    meaning: word.headlineMeaning,
                    hint: word.bestMnemonic?.mnemonic,
                    roots: word.rootsSummary,
                    lapses: word.lapses
                )
            }
        )
        if WidgetStore.write(snapshot) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
