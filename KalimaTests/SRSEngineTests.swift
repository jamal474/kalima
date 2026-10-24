import XCTest
@testable import Kalima

/// Tests for the FSRS-6 scheduler and the SRSEngine bridge.
///
/// Expected numbers come from the reference implementation (py-fsrs 6.1.0,
/// fuzzing off). All dates are UTC with a 4 AM study-day rollover.
@MainActor
final class SRSEngineTests: XCTestCase {

    /// 2026-01-05 12:00 UTC
    let t0 = Date(timeIntervalSince1970: 1_767_614_400)

    var scheduler: FSRSScheduler {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        var s = FSRSScheduler()
        s.enableFuzzing = false
        s.studyDay = StudyDay(dayStartHour: 4, calendar: cal)
        return s
    }

    private func review(_ state: MemoryState, _ rating: ReviewRating, at date: Date) -> MemoryState {
        scheduler.review(state, rating: rating, at: date, fuzz: false)
    }

    // MARK: - New cards

    func testNew_good_movesToSecondLearningStep() {
        let s = review(MemoryState(), .good, at: t0)
        XCTAssertEqual(s.phase, .learning(step: 1))
        XCTAssertEqual(s.stability!, 3.2602, accuracy: 1e-6)
        XCTAssertEqual(s.difficulty!, 4.884632, accuracy: 1e-5)
        XCTAssertEqual(s.due, t0.addingTimeInterval(600))
        XCTAssertEqual(s.scheduledDays, 0)
    }

    func testNew_again_restartsFirstStep() {
        let s = review(MemoryState(), .again, at: t0)
        XCTAssertEqual(s.phase, .learning(step: 0))
        XCTAssertEqual(s.stability!, 0.2172, accuracy: 1e-6)
        XCTAssertEqual(s.difficulty!, 7.0114, accuracy: 1e-5)
        XCTAssertEqual(s.due, t0.addingTimeInterval(60))
    }

    func testNew_hard_waitsBetweenSteps() {
        let s = review(MemoryState(), .hard, at: t0)
        XCTAssertEqual(s.phase, .learning(step: 0))
        XCTAssertEqual(s.due, t0.addingTimeInterval(330))   // (1m + 10m) / 2
    }

    func testNew_easy_graduatesImmediately() {
        let s = review(MemoryState(), .easy, at: t0)
        XCTAssertEqual(s.phase, .review)
        XCTAssertEqual(s.stability!, 16.1507, accuracy: 1e-6)
        XCTAssertEqual(s.scheduledDays, 16)
    }

    func testGoodGood_graduatesWithShortTermStability() {
        let a = review(MemoryState(), .good, at: t0)
        let b = review(a, .good, at: t0.addingTimeInterval(600))
        XCTAssertEqual(b.phase, .review)
        XCTAssertEqual(b.stability!, 3.536244, accuracy: 1e-5)
        XCTAssertEqual(b.difficulty!, 4.868057, accuracy: 1e-5)
        XCTAssertEqual(b.scheduledDays, 4)
        // Due at the 4 AM rollover, 4 study days later: 2026-01-09 04:00 UTC.
        XCTAssertEqual(b.due, Date(timeIntervalSince1970: 1_767_931_200))
    }

    // MARK: - Review cards

    private func graduated() -> MemoryState {
        let a = review(MemoryState(), .good, at: t0)
        return review(a, .good, at: t0.addingTimeInterval(600))
    }

    func testReview_goodOnTime() {
        let s = review(graduated(), .good, at: t0.addingTimeInterval(3 * 86_400))
        XCTAssertEqual(s.stability!, 11.687149, accuracy: 1e-4)
        XCTAssertEqual(s.scheduledDays, 12)
    }

    func testReview_overdueGoodEarnsLongerInterval() {
        let onTime = review(graduated(), .good, at: t0.addingTimeInterval(3 * 86_400))
        let late = review(graduated(), .good, at: t0.addingTimeInterval(9 * 86_400))
        XCTAssertEqual(late.stability!, 21.376786, accuracy: 1e-4)
        XCTAssertGreaterThan(late.scheduledDays, onTime.scheduledDays)
    }

    func testReview_againLapsesIntoRelearning() {
        let s = review(graduated(), .again, at: t0.addingTimeInterval(3 * 86_400))
        XCTAssertEqual(s.phase, .relearning(step: 0))
        XCTAssertEqual(s.lapses, 1)
        XCTAssertEqual(s.stability!, 1.14423, accuracy: 1e-4)
        XCTAssertEqual(s.difficulty!, 7.226127, accuracy: 1e-4)
    }

    // MARK: - Study day

    func testStudyDay_lateNightCountsAsSameDay() {
        let day = scheduler.studyDay
        let eveningMonday = t0                                              // Mon 12:00
        let afterMidnight = Date(timeIntervalSince1970: 1_767_663_000)      // Tue 01:30
        let tuesdayMorning = Date(timeIntervalSince1970: 1_767_675_600)     // Tue 05:00
        XCTAssertEqual(day.daysBetween(eveningMonday, afterMidnight), 0)
        XCTAssertEqual(day.daysBetween(eveningMonday, tuesdayMorning), 1)
        XCTAssertEqual(day.key(for: afterMidnight), "2026-01-05")
    }

    // MARK: - Legacy SM-2 conversion

    func testSM2Conversion_keepsIntervalAsStability() {
        let m = scheduler.memoryFromSM2(easeFactor: 2.5, intervalDays: 10)
        XCTAssertEqual(m.stability, 10.0, accuracy: 1e-6)
        XCTAssertEqual(m.difficulty, 7.06, accuracy: 0.01)
    }

    func testEngine_convertsLegacyReviewCard() {
        let legacy = SRSData(status: .review, nextReviewDate: t0, interval: 10, easeFactor: 2.5)
        let result = SRSEngine.processReview(currentData: legacy, rating: .good,
                                             reviewedAt: t0, scheduler: scheduler)
        XCTAssertEqual(result.updatedData.cardStatus, .review)
        XCTAssertNotNil(result.updatedData.stability)
        XCTAssertGreaterThan(result.scheduledIntervalDays, 10)
        XCTAssertEqual(result.updatedData.reps, 1)
    }

    func testEngine_newCardReportsWasNew() {
        let result = SRSEngine.processReview(currentData: SRSData(), rating: .good,
                                             reviewedAt: t0, scheduler: scheduler)
        XCTAssertTrue(result.wasNew)
        XCTAssertEqual(result.updatedData.cardStatus, .learning(step: 1))
    }

    func testIntervalLabels() {
        XCTAssertEqual(SRSEngine.formatInterval(from: t0, to: t0.addingTimeInterval(60), days: 0), "1m")
        XCTAssertEqual(SRSEngine.formatInterval(from: t0, to: t0, days: 12), "12d")
        XCTAssertEqual(SRSEngine.formatInterval(from: t0, to: t0, days: 45), "1.5mo")
        // Rating bar wording
        XCTAssertEqual(SRSEngine.formatInterval(from: t0, to: t0.addingTimeInterval(600), days: 0, long: true), "10 min")
        XCTAssertEqual(SRSEngine.formatInterval(from: t0, to: t0, days: 1, long: true), "1 day")
        XCTAssertEqual(SRSEngine.formatInterval(from: t0, to: t0, days: 6, long: true), "6 days")
        XCTAssertEqual(SRSEngine.formatInterval(from: t0, to: t0, days: 45, long: true), "1.5 mo")
    }
}
