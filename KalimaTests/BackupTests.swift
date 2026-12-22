import Foundation
import SwiftData
import XCTest
@testable import Kalima

@MainActor
final class BackupTests: XCTestCase {

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema([Word.self, ReviewLog.self])
        return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
    }

    private func addSample(to context: ModelContext) throws -> Word {
        let word = Word(term: "obdurate", partOfSpeech: "adjective", meaning: "stubborn", synonyms: ["adamant"],
                        roots: [RootPart(part: "dur", kind: "root", meaning: "hard", origin: "Latin")])
        word.srsData.cardStatus = .review
        word.srsData.stability = 12.5
        word.srsData.lapses = 2
        context.insert(word)
        context.insert(ReviewLog(wordID: word.id, term: word.term, rating: 3, reviewedAt: Date(),
                                 studyDayKey: "2026-12-22", phaseBefore: "new", wasNew: true, elapsedDays: 0,
                                 scheduledDays: 3, stability: 12.5, difficulty: 5, durationMs: 900))
        try context.save()
        return word
    }

    func testRoundTrip_restoresWordsScheduleAndHistory() throws {
        let source = try makeContainer(), target = try makeContainer()
        let original = try addSample(to: source.mainContext)
        let data = try BackupService.export(context: source.mainContext)

        let summary = try BackupService.restore(data, context: target.mainContext)

        XCTAssertEqual(summary, .init(added: 1, updated: 0, skipped: 0))
        let word = try XCTUnwrap(target.mainContext.fetch(FetchDescriptor<Word>()).first)
        XCTAssertEqual(word.id, original.id)
        XCTAssertEqual(word.term, "obdurate")
        XCTAssertEqual(word.synonyms, ["adamant"])
        XCTAssertEqual(word.roots?.first?.meaning, "hard")
        XCTAssertEqual(word.srsData.cardStatus, .review)
        XCTAssertEqual(word.srsData.stability, 12.5)
        XCTAssertEqual(word.lapses, 2)
        XCTAssertNil(word.lastSyncedAt)
        XCTAssertEqual(try target.mainContext.fetchCount(FetchDescriptor<ReviewLog>()), 1)
    }

    func testRestoringTwice_addsNothing() throws {
        let container = try makeContainer()
        _ = try addSample(to: container.mainContext)
        let data = try BackupService.export(context: container.mainContext)

        let summary = try BackupService.restore(data, context: container.mainContext)

        XCTAssertEqual(summary, .init(added: 0, updated: 0, skipped: 1))
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Word>()), 1)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<ReviewLog>()), 1)
    }

    func testNewerLocalProgress_isKept() throws {
        let container = try makeContainer()
        let word = try addSample(to: container.mainContext)
        let data = try BackupService.export(context: container.mainContext)
        word.srsData.stability = 40
        word.updatedAt = Date().addingTimeInterval(60)

        _ = try BackupService.restore(data, context: container.mainContext)

        XCTAssertEqual(word.srsData.stability, 40)
    }

    func testOtherFiles_areRejected() throws {
        let container = try makeContainer()
        XCTAssertThrowsError(try BackupService.restore(Data("{}".utf8), context: container.mainContext))
        XCTAssertThrowsError(try BackupService.restore(Data("not json".utf8), context: container.mainContext))
    }
}
