import Foundation
import SwiftData
import SwiftUI

/// Runs one study session.
///
/// What changed from v1:
/// • Learning steps now work *inside* the session: a word you miss comes back
///   after ~1 minute (or 10) instead of disappearing until the next session.
/// • New words are capped per study day (not per session) and mixed in between
///   reviews rather than dumped at the end.
/// • Due reviews are ordered by lowest recall probability first, so if you stop
///   early you've covered the words most likely to be forgotten.
/// • Every rating is logged, and can be undone.
@Observable
final class ReviewSessionViewModel {

    enum QueueKind { case new, learning, review }

    // Current card
    private(set) var currentCard: Word?
    private(set) var currentKind: QueueKind = .review
    var isShowingAnswer: Bool = false
    private(set) var intervalLabels: [ReviewRating: String] = [:]

    // Status
    private(set) var sessionCompleted: Bool = false
    private(set) var hasStarted: Bool = false
    private(set) var isPractice: Bool = false

    // Queues
    private var reviewQueue: [Word] = []
    private var newQueue: [Word] = []
    private var learningQueue: [Word] = []      // kept sorted by due date
    private var newGap = 3
    private var sinceLastNew = 0

    /// meaningGroup → terms in your collection (shown on the answer side).
    private(set) var groupMembers: [String: [String]] = [:]

    // Session stats
    private(set) var reviewedCount = 0
    private(set) var againCount = 0
    private(set) var newIntroduced = 0
    private(set) var missed: [Word] = []
    private(set) var startedAt = Date()
    private(set) var touchedWords: [Word] = []
    private var shownAt = Date()
    private var plannedTotal = 0

    private struct UndoEntry {
        let word: Word
        let previousData: SRSData
        let previousTags: [String]
        let previousUpdatedAt: Date?
        var log: ReviewLog?
        let reviewQueue: [Word]
        let newQueue: [Word]
        let learningQueue: [Word]
        let kind: QueueKind
        let sinceLastNew: Int
        let reviewedCount: Int
        let againCount: Int
        let newIntroduced: Int
        let missed: [Word]
    }
    private var undoStack: [UndoEntry] = []
    var canUndo: Bool { !undoStack.isEmpty && !sessionCompleted }

    // MARK: - Remaining counts (Anki-style "new · learning · review")

    var remainingNew: Int { newQueue.count + (currentKind == .new && currentCard != nil ? 1 : 0) }
    var remainingLearning: Int { learningQueue.count + (currentKind == .learning && currentCard != nil ? 1 : 0) }
    var remainingReview: Int { reviewQueue.count + (currentKind == .review && currentCard != nil ? 1 : 0) }

    var progress: Double {
        let left = remainingNew + remainingLearning + remainingReview
        let done = reviewedCount
        guard done + left > 0 else { return 1 }
        return Double(done) / Double(done + left)
    }

    var accuracy: Double? {
        guard reviewedCount > 0 else { return nil }
        return Double(reviewedCount - againCount) / Double(reviewedCount)
    }

    var minutesSpent: Int {
        max(1, Int((Date().timeIntervalSince(startedAt) / 60).rounded()))
    }

    // MARK: - Building the queue

    /// Builds today's queue. `extraNew` lets you study beyond the daily limit.
    func start(context: ModelContext, extraNew: Int = 0) {
        let now = Date()
        let scheduler = StudySettings.scheduler
        let all = (try? context.fetch(FetchDescriptor<Word>())) ?? []
        let quota = StudyPlanner.remainingNewQuota(context: context, now: now) + extraNew

        var reviews: [(word: Word, recall: Double)] = []
        var learning: [Word] = []
        var fresh: [Word] = []

        for word in all {
            let due = word.srsData.nextReviewDate ?? now
            switch word.srsData.cardStatus {
            case .new:
                fresh.append(word)
            case .learning, .relearning:
                if due <= now.addingTimeInterval(StudyPlanner.learnAhead) { learning.append(word) }
            case .review:
                if due <= now {
                    let r = SRSEngine.retrievability(of: word.srsData, at: now, scheduler: scheduler) ?? 0
                    reviews.append((word: word, recall: r))
                }
            }
        }

        reviewQueue = reviews.sorted { $0.recall < $1.recall }.map { $0.word }
        newQueue = Array(fresh.sorted { $0.createdAt < $1.createdAt }.prefix(max(0, quota)))
        learningQueue = learning.sorted { ($0.srsData.nextReviewDate ?? now) < ($1.srsData.nextReviewDate ?? now) }
        newGap = newQueue.isEmpty ? 0 : max(1, min(4, reviewQueue.count / max(newQueue.count, 1)))
        sinceLastNew = newGap   // allow a new word early so its learning steps fit in the session

        buildGroups(from: all)
        resetStats()
        plannedTotal = reviewQueue.count + newQueue.count + learningQueue.count
        hasStarted = true
        advance()
    }

    /// Flip through a fixed list (e.g. your hard words) without touching the schedule.
    func startPractice(words: [Word], context: ModelContext) {
        isPractice = true
        buildGroups(from: (try? context.fetch(FetchDescriptor<Word>())) ?? words)
        reviewQueue = words.shuffled()
        newQueue = []
        learningQueue = []
        newGap = 0
        resetStats()
        plannedTotal = reviewQueue.count
        hasStarted = true
        advance()
    }

    private func buildGroups(from words: [Word]) {
        var groups: [String: [String]] = [:]
        for word in words {
            if let group = word.meaningGroup { groups[group, default: []].append(word.term) }
        }
        groupMembers = groups
    }

    /// Other words you're learning with the same meaning group.
    func groupmates(of word: Word) -> [String] {
        guard let group = word.meaningGroup else { return [] }
        return (groupMembers[group] ?? []).filter { $0 != word.term }.sorted()
    }

    private func resetStats() {
        reviewedCount = 0
        againCount = 0
        newIntroduced = 0
        missed = []
        touchedWords = []
        undoStack = []
        startedAt = Date()
        sessionCompleted = false
    }

    // MARK: - Moving through the queue

    private func advance() {
        let now = Date()

        // 1. A learning step that has come due.
        if let first = learningQueue.first, (first.srsData.nextReviewDate ?? now) <= now {
            show(learningQueue.removeFirst(), as: .learning)
            return
        }
        // 2. Mix new words in between reviews.
        if !newQueue.isEmpty && (reviewQueue.isEmpty || sinceLastNew >= newGap) {
            sinceLastNew = 0
            show(newQueue.removeFirst(), as: .new)
            return
        }
        // 3. Reviews, most at-risk first.
        if !reviewQueue.isEmpty {
            sinceLastNew += 1
            show(reviewQueue.removeFirst(), as: .review)
            return
        }
        // 4. Nothing else left: pull pending learning steps forward (Anki's "learn ahead").
        if let first = learningQueue.first,
           (first.srsData.nextReviewDate ?? now) <= now.addingTimeInterval(StudyPlanner.learnAhead) {
            show(learningQueue.removeFirst(), as: .learning)
            return
        }
        finish()
    }

    private func show(_ word: Word, as kind: QueueKind) {
        currentCard = word
        currentKind = kind
        isShowingAnswer = false
        shownAt = Date()
        intervalLabels = isPractice ? [:] : SRSEngine.intervalLabels(for: word.srsData, long: true)
    }

    private func finish() {
        currentCard = nil
        isShowingAnswer = false
        sessionCompleted = true
    }

    func revealAnswer() {
        isShowingAnswer = true
        if let card = currentCard, !isPractice {
            // Refresh in case time passed while thinking (learning steps are minute-based).
            intervalLabels = SRSEngine.intervalLabels(for: card.srsData, long: true)
        }
    }

    // MARK: - Rating

    func submitRating(_ rating: ReviewRating, context: ModelContext) {
        guard let card = currentCard else { return }

        if isPractice {
            reviewedCount += 1
            if rating == .again {
                againCount += 1
                if !missed.contains(where: { $0.id == card.id }) { missed.append(card) }
                reviewQueue.append(card)          // see it once more before the end
            }
            advance()
            return
        }

        let now = Date()
        var undo = UndoEntry(
            word: card, previousData: card.srsData, previousTags: card.tags,
            previousUpdatedAt: card.updatedAt, log: nil,
            reviewQueue: reviewQueue, newQueue: newQueue, learningQueue: learningQueue,
            kind: currentKind, sinceLastNew: sinceLastNew,
            reviewedCount: reviewedCount, againCount: againCount,
            newIntroduced: newIntroduced, missed: missed
        )

        let phaseBefore = card.srsData.cardStatus.firestoreValue
        let result = SRSEngine.processReview(currentData: card.srsData, rating: rating, reviewedAt: now)
        card.srsData = result.updatedData
        card.touch()

        // Leech: forgotten again and again → tag it so you can fix the mnemonic.
        if result.didLapse, (card.srsData.lapses ?? 0) >= StudySettings.leechThreshold,
           !card.tags.contains("leech") {
            card.tags.append("leech")
        }

        let log = ReviewLog(
            wordID: card.id, term: card.term, rating: rating.rawValue, reviewedAt: now,
            studyDayKey: StudySettings.studyDay.key(for: now), phaseBefore: phaseBefore,
            wasNew: result.wasNew, elapsedDays: result.elapsedDays,
            scheduledDays: result.scheduledIntervalDays,
            stability: card.srsData.stability ?? 0, difficulty: card.srsData.difficulty ?? 0,
            durationMs: Int(min(now.timeIntervalSince(shownAt), 120) * 1000)
        )
        context.insert(log)
        do {
            try context.save()
        } catch {
            print("Error saving SRS rating: \(error.localizedDescription)")
        }

        undo.log = log
        undoStack.append(undo)
        if undoStack.count > 20 { undoStack.removeFirst() }

        reviewedCount += 1
        if result.wasNew { newIntroduced += 1 }
        if rating == .again {
            againCount += 1
            if !missed.contains(where: { $0.id == card.id }) { missed.append(card) }
        }
        if !touchedWords.contains(where: { $0.id == card.id }) { touchedWords.append(card) }

        // Still in learning/relearning? Put it back so its next step happens this session.
        switch card.srsData.cardStatus {
        case .learning, .relearning:
            insertIntoLearning(card)
        default:
            break
        }

        advance()
    }

    private func insertIntoLearning(_ word: Word) {
        let due = word.srsData.nextReviewDate ?? Date()
        let index = learningQueue.firstIndex { ($0.srsData.nextReviewDate ?? Date()) > due } ?? learningQueue.count
        learningQueue.insert(word, at: index)
    }

    // MARK: - Undo

    func undoLastRating(context: ModelContext) {
        guard let entry = undoStack.popLast() else { return }
        entry.word.srsData = entry.previousData
        entry.word.tags = entry.previousTags
        entry.word.updatedAt = entry.previousUpdatedAt
        if let log = entry.log { context.delete(log) }
        try? context.save()

        reviewQueue = entry.reviewQueue
        newQueue = entry.newQueue
        learningQueue = entry.learningQueue
        sinceLastNew = entry.sinceLastNew
        reviewedCount = entry.reviewedCount
        againCount = entry.againCount
        newIntroduced = entry.newIntroduced
        missed = entry.missed
        sessionCompleted = false
        show(entry.word, as: entry.kind)
    }
}
