import Foundation
import SwiftData
import Observation

/// Adds roots, mnemonics, synonyms and a GRE sentence to words saved before v2
/// (or whose enrichment failed). Runs one word at a time and waits out short
/// free-tier rate limits instead of failing.
@Observable
final class EnrichmentBackfill {
    static let shared = EnrichmentBackfill()
    private init() {}

    private(set) var isRunning = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var message: String? = nil
    private var task: Task<Void, Never>? = nil

    static func pendingCount(_ words: [Word]) -> Int {
        words.filter { $0.enrichedAt == nil }.count
    }

    func start(context: ModelContext) {
        guard !isRunning else { return }
        guard WordEnrichmentService.shared.isConfigured else {
            message = "Add a free Groq or Gemini key first."
            return
        }
        let firstBatch = Self.pending(in: context)
        total = firstBatch.count
        done = 0
        message = nil
        guard !firstBatch.isEmpty else {
            message = "Every word already has roots and mnemonics."
            return
        }
        isRunning = true

        task = Task {
            var failures = 0
            var attempted = Set<UUID>()
            var queue = firstBatch
            var stop = false
            while !queue.isEmpty && !stop {
                for word in queue {
                    attempted.insert(word.id)
                    var attempts = 0
                    while true {
                        if Task.isCancelled { stop = true; break }
                        do {
                            try await WordEnrichmentService.shared.enrich(word: word)
                            try? context.save()
                            break
                        } catch GeminiError.rateLimited(let after) {
                            attempts += 1
                            let wait = Self.seconds(from: after) ?? 30
                            if attempts > 3 || wait > 120 {
                                message = "Paused by the free-tier rate limit. Try again in \(after)."
                                stop = true
                                break
                            }
                            message = "Waiting \(Int(wait))s for the rate limit…"
                            try? await Task.sleep(for: .seconds(wait + 1))
                            message = nil
                        } catch {
                            print("Backfill failed for \(word.term): \(error.localizedDescription)")
                            failures += 1
                            break
                        }
                    }
                    if stop { break }
                    done += 1
                    try? await Task.sleep(for: .seconds(3))
                }
                // Words saved while this was running (for example from Add word) join in.
                if !stop {
                    queue = Self.pending(in: context).filter { !attempted.contains($0.id) }
                    total += queue.count
                }
            }
            isRunning = false
            if message == nil {
                message = failures == 0 ? "Updated \(done) words." : "Updated \(done - failures) words; \(failures) failed."
            }
            await FirebaseService.shared.syncChanged(context: context)
            WidgetPublisher.publish(context: context)
        }
    }

    /// Words that have never had their AI notes (GRE sense, roots, mnemonics), oldest first.
    private static func pending(in context: ModelContext) -> [Word] {
        ((try? context.fetch(FetchDescriptor<Word>())) ?? [])
            .filter { $0.enrichedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
    }

    func cancel() {
        task?.cancel()
        isRunning = false
        message = "Stopped after \(done) words."
    }

    /// "10.5s", "1m30s", "17s", "1m" → seconds.
    static func seconds(from text: String) -> Double? {
        var total = 0.0
        var matched = false
        if let m = text.range(of: #"(\d+(\.\d+)?)m(?!s)"#, options: .regularExpression) {
            total += (Double(text[m].dropLast()) ?? 0) * 60
            matched = true
        }
        if let s = text.range(of: #"(\d+(\.\d+)?)s"#, options: .regularExpression) {
            total += Double(text[s].dropLast()) ?? 0
            matched = true
        }
        return matched ? total : nil
    }
}
