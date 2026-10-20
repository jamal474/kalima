import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// FSRS-6 (Free Spaced Repetition Scheduler)
//
// A faithful Swift port of the reference implementation (py-fsrs 6.x), the same
// model Anki uses since 23.10. Compared with the old SM-2 variant it:
//   • models each word with Stability (days until recall drops to 90%) and
//     Difficulty (1–10), learned from how you actually rate it;
//   • schedules by a target retention you choose (default 90%) instead of a
//     fixed ease multiplier;
//   • gives credit for remembering an overdue word (SM-2 ignored the delay);
//   • knows each word's current recall probability, which drives the
//     "at-risk first" ordering, the hard-words widget and the forecast.
//
// Pure Foundation and `nonisolated`, so it is unit-testable off the main actor.
// ─────────────────────────────────────────────────────────────────────────────

nonisolated enum ReviewRating: Int, CaseIterable, Codable, Sendable {
    case again = 1, hard = 2, good = 3, easy = 4

    var title: String {
        switch self {
        case .again: return "Again"
        case .hard:  return "Hard"
        case .good:  return "Good"
        case .easy:  return "Easy"
        }
    }
}

/// Which queue a card is in. `step` indexes into the learning/relearning steps.
nonisolated enum MemoryPhase: Equatable, Sendable {
    case new
    case learning(step: Int)
    case review
    case relearning(step: Int)
}

/// Everything the scheduler needs to know about one word.
nonisolated struct MemoryState: Equatable, Sendable {
    var phase: MemoryPhase = .new
    var stability: Double? = nil
    var difficulty: Double? = nil
    var due: Date = Date()
    var lastReview: Date? = nil
    var scheduledDays: Int = 0
    var reps: Int = 0
    var lapses: Int = 0
}

/// The "study day" rolls over at `dayStartHour` (default 4 AM), not midnight,
/// so a late-night session still counts as the same day and anything due
/// "tomorrow" is ready from 4 AM — in time for a morning session.
nonisolated struct StudyDay: Sendable {
    var dayStartHour: Int = 4
    var calendar: Calendar = .current

    /// The moment the study day containing `date` began (e.g. today 04:00).
    func start(of date: Date) -> Date {
        let shifted = date.addingTimeInterval(-Double(dayStartHour) * 3600)
        let midnight = calendar.startOfDay(for: shifted)
        return calendar.date(byAdding: .hour, value: dayStartHour, to: midnight) ?? midnight
    }

    /// Whole study days between two moments (0 = same study day).
    func daysBetween(_ from: Date, _ to: Date) -> Int {
        let a = start(of: from), b = start(of: to)
        let raw = calendar.dateComponents([.day], from: a, to: b).day ?? 0
        return raw
    }

    /// The moment a card scheduled `days` from the study day of `date` becomes due.
    func due(addingDays days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: start(of: date)) ?? date
    }

    /// A stable key like "2026-10-20" for the study day containing `date`.
    func key(for date: Date) -> String {
        let comps = calendar.dateComponents([.year, .month, .day],
                                            from: date.addingTimeInterval(-Double(dayStartHour) * 3600))
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }
}

nonisolated struct FSRSScheduler: Sendable {

    /// FSRS-6 default weights (py-fsrs 6.1). They fit the average learner well;
    /// they can be re-optimised later from the review log.
    static let defaultWeights: [Double] = [
        0.2172, 1.1771, 3.2602, 16.1507, 7.0114, 0.57, 2.0966, 0.0069, 1.5261,
        0.112, 1.0178, 1.849, 0.1133, 0.3127, 2.2934, 0.2191, 3.0004, 0.7536,
        0.3332, 0.1437, 0.2
    ]

    static let stabilityMin = 0.001
    static let minDifficulty = 1.0
    static let maxDifficulty = 10.0

    var w: [Double] = FSRSScheduler.defaultWeights
    var desiredRetention: Double = 0.9
    /// Seconds. Default 1 min, 10 min.
    var learningSteps: [TimeInterval] = [60, 600]
    /// Seconds. Default 10 min.
    var relearningSteps: [TimeInterval] = [600]
    var maximumInterval: Int = 36500
    var enableFuzzing: Bool = true
    var studyDay: StudyDay = StudyDay()

    /// Where a review sends the card: a short learning step or whole days.
    private enum NextStep { case seconds(TimeInterval), days(Int) }

    var decay: Double { -w[20] }
    var factor: Double { pow(0.9, 1.0 / decay) - 1.0 }

    // MARK: - Public API

    /// Probability (0…1) that the word is recalled at `date`.
    func retrievability(of state: MemoryState, at date: Date) -> Double {
        guard let last = state.lastReview, let s = state.stability else { return 0 }
        let elapsed = Double(max(0, studyDay.daysBetween(last, date)))
        return pow(1.0 + factor * elapsed / s, decay)
    }

    /// Applies one review and returns the new state.
    func review(_ input: MemoryState, rating: ReviewRating, at now: Date,
                fuzz: Bool? = nil) -> MemoryState {
        var rng = SystemRandomNumberGenerator()
        return review(input, rating: rating, at: now, fuzz: fuzz ?? enableFuzzing, using: &rng)
    }

    func review<G: RandomNumberGenerator>(_ input: MemoryState, rating: ReviewRating, at now: Date,
                                          fuzz: Bool, using rng: inout G) -> MemoryState {
        var card = input
        let elapsed: Int? = card.lastReview.map { studyDay.daysBetween($0, now) }
        let r = rating.rawValue
        var next: NextStep

        switch card.phase {

        case .new, .learning:
            var step: Int = 0
            if case .learning(let s) = card.phase { step = s }

            if card.stability == nil || card.difficulty == nil {
                card.stability = initialStability(r)
                card.difficulty = initialDifficulty(r)
            } else if let e = elapsed, e < 1 {
                card.stability = shortTermStability(card.stability!, r)
                card.difficulty = nextDifficulty(card.difficulty!, r)
            } else {
                card.stability = nextStability(card.difficulty!, card.stability!,
                                               retrievability(of: card, at: now), r)
                card.difficulty = nextDifficulty(card.difficulty!, r)
            }

            if learningSteps.isEmpty || (step >= learningSteps.count && rating != .again) {
                card.phase = .review
                next = .days(nextInterval(card.stability!))
            } else {
                switch rating {
                case .again:
                    card.phase = .learning(step: 0)
                    next = .seconds(learningSteps[0])
                case .hard:
                    card.phase = .learning(step: step)
                    if step == 0 && learningSteps.count == 1 {
                        next = .seconds(learningSteps[0] * 1.5)
                    } else if step == 0 && learningSteps.count >= 2 {
                        next = .seconds((learningSteps[0] + learningSteps[1]) / 2.0)
                    } else {
                        next = .seconds(learningSteps[step])
                    }
                case .good:
                    if step + 1 == learningSteps.count {
                        card.phase = .review
                        next = .days(nextInterval(card.stability!))
                    } else {
                        card.phase = .learning(step: step + 1)
                        next = .seconds(learningSteps[step + 1])
                    }
                case .easy:
                    card.phase = .review
                    next = .days(nextInterval(card.stability!))
                }
            }

        case .review:
            if let e = elapsed, e < 1 {
                card.stability = shortTermStability(card.stability!, r)
            } else {
                card.stability = nextStability(card.difficulty!, card.stability!,
                                               retrievability(of: card, at: now), r)
            }
            card.difficulty = nextDifficulty(card.difficulty!, r)

            if rating == .again {
                card.lapses += 1
                if relearningSteps.isEmpty {
                    next = .days(nextInterval(card.stability!))
                } else {
                    card.phase = .relearning(step: 0)
                    next = .seconds(relearningSteps[0])
                }
            } else {
                next = .days(nextInterval(card.stability!))
            }

        case .relearning(let step):
            if let e = elapsed, e < 1 {
                card.stability = shortTermStability(card.stability!, r)
                card.difficulty = nextDifficulty(card.difficulty!, r)
            } else {
                card.stability = nextStability(card.difficulty!, card.stability!,
                                               retrievability(of: card, at: now), r)
                card.difficulty = nextDifficulty(card.difficulty!, r)
            }

            if relearningSteps.isEmpty || (step >= relearningSteps.count && rating != .again) {
                card.phase = .review
                next = .days(nextInterval(card.stability!))
            } else {
                switch rating {
                case .again:
                    card.phase = .relearning(step: 0)
                    next = .seconds(relearningSteps[0])
                case .hard:
                    card.phase = .relearning(step: step)
                    if step == 0 && relearningSteps.count == 1 {
                        next = .seconds(relearningSteps[0] * 1.5)
                    } else if step == 0 && relearningSteps.count >= 2 {
                        next = .seconds((relearningSteps[0] + relearningSteps[1]) / 2.0)
                    } else {
                        next = .seconds(relearningSteps[step])
                    }
                case .good:
                    if step + 1 == relearningSteps.count {
                        card.phase = .review
                        next = .days(nextInterval(card.stability!))
                    } else {
                        card.phase = .relearning(step: step + 1)
                        next = .seconds(relearningSteps[step + 1])
                    }
                case .easy:
                    card.phase = .review
                    next = .days(nextInterval(card.stability!))
                }
            }
        }

        switch next {
        case .seconds(let secs):
            card.scheduledDays = 0
            card.due = now.addingTimeInterval(secs)
        case .days(var days):
            if fuzz && card.phase == .review { days = fuzzedInterval(days, using: &rng) }
            card.scheduledDays = days
            card.due = studyDay.due(addingDays: days, to: now)
        }
        card.lastReview = now
        card.reps += 1
        return card
    }

    /// What each button would do right now (no fuzz) — used for the labels
    /// under the rating buttons ("10m", "3d", …).
    func preview(_ state: MemoryState, at now: Date) -> [ReviewRating: MemoryState] {
        var out: [ReviewRating: MemoryState] = [:]
        for rating in ReviewRating.allCases {
            out[rating] = review(state, rating: rating, at: now, fuzz: false)
        }
        return out
    }

    /// Converts an SM-2 card (ease factor + interval) into an FSRS memory state,
    /// the same way Anki does when FSRS is switched on without review history.
    func memoryFromSM2(easeFactor: Double, intervalDays: Int, sm2Retention: Double = 0.9)
        -> (stability: Double, difficulty: Double)
    {
        let interval = max(Double(intervalDays), FSRSScheduler.stabilityMin)
        let stability = interval * factor / (pow(sm2Retention, 1.0 / decay) - 1.0)
        let denom = exp(w[8]) * pow(stability, -w[9]) * expm1((1.0 - sm2Retention) * w[10])
        let difficulty = 11.0 - (easeFactor - 1.0) / denom
        return (max(stability, FSRSScheduler.stabilityMin), clampDifficulty(difficulty))
    }

    // MARK: - Model equations

    func nextInterval(_ stability: Double) -> Int {
        let raw = (stability / factor) * (pow(desiredRetention, 1.0 / decay) - 1.0)
        var days = Int(raw.rounded())
        days = max(days, 1)
        days = min(days, maximumInterval)
        return days
    }

    func initialStability(_ r: Int) -> Double {
        max(w[r - 1], FSRSScheduler.stabilityMin)
    }

    func initialDifficulty(_ r: Int) -> Double {
        clampDifficulty(w[4] - exp(w[5] * Double(r - 1)) + 1.0)
    }

    func shortTermStability(_ s: Double, _ r: Int) -> Double {
        var inc = exp(w[17] * (Double(r) - 3.0 + w[18])) * pow(s, -w[19])
        if r >= 3 { inc = max(inc, 1.0) }
        return max(s * inc, FSRSScheduler.stabilityMin)
    }

    func nextDifficulty(_ d: Double, _ r: Int) -> Double {
        let target = initialDifficulty(ReviewRating.easy.rawValue)
        let delta = -(w[6] * (Double(r) - 3.0))
        let damped = d + (10.0 - d) * delta / 9.0
        return clampDifficulty(w[7] * target + (1.0 - w[7]) * damped)
    }

    func nextStability(_ d: Double, _ s: Double, _ rr: Double, _ r: Int) -> Double {
        let value: Double
        if r == 1 {
            let longTerm = w[11] * pow(d, -w[12]) * (pow(s + 1.0, w[13]) - 1.0) * exp((1.0 - rr) * w[14])
            let shortTerm = s / exp(w[17] * w[18])
            value = min(longTerm, shortTerm)
        } else {
            let hardPenalty = r == 2 ? w[15] : 1.0
            let easyBonus = r == 4 ? w[16] : 1.0
            value = s * (1.0 + exp(w[8]) * (11.0 - d) * pow(s, -w[9])
                         * (exp((1.0 - rr) * w[10]) - 1.0) * hardPenalty * easyBonus)
        }
        return max(value, FSRSScheduler.stabilityMin)
    }

    func clampDifficulty(_ d: Double) -> Double {
        min(max(d, FSRSScheduler.minDifficulty), FSRSScheduler.maxDifficulty)
    }

    // MARK: - Fuzz (spreads reviews so words added together don't stay clumped)

    func fuzzedInterval<G: RandomNumberGenerator>(_ days: Int, using rng: inout G) -> Int {
        guard Double(days) >= 2.5 else { return days }
        let ranges: [(start: Double, end: Double, factor: Double)] = [
            (2.5, 7.0, 0.15), (7.0, 20.0, 0.1), (20.0, .infinity, 0.05)
        ]
        var delta = 1.0
        for range in ranges {
            delta += range.factor * max(min(Double(days), range.end) - range.start, 0.0)
        }
        var minIvl = Int((Double(days) - delta).rounded())
        var maxIvl = Int((Double(days) + delta).rounded())
        minIvl = max(2, minIvl)
        maxIvl = min(maxIvl, maximumInterval)
        minIvl = min(minIvl, maxIvl)
        let roll = Double.random(in: 0..<1, using: &rng)
        let fuzzed = Int((roll * Double(maxIvl - minIvl + 1) + Double(minIvl)).rounded())
        return min(fuzzed, maximumInterval)
    }
}
