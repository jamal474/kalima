import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Saves every word, its schedule and the review history to one JSON file, and
/// merges such a file back in. API keys are never included.
enum BackupService {
    static let format = "kalima-backup"
    static let version = 1

    struct Summary: Equatable {
        var added = 0
        var updated = 0
        var skipped = 0
    }

    enum BackupError: LocalizedError {
        case notABackup
        case newerVersion

        var errorDescription: String? {
            switch self {
            case .notABackup: return "That file isn't a kalima backup."
            case .newerVersion: return "That backup was made by a newer version of kalima. Update the app first."
            }
        }
    }

    // MARK: Export

    static func export(context: ModelContext) throws -> Data {
        let words = try context.fetch(FetchDescriptor<Word>(sortBy: [SortDescriptor(\.term)]))
        let logs = try context.fetch(FetchDescriptor<ReviewLog>(sortBy: [SortDescriptor(\.reviewedAt)]))

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let logData = try encoder.encode(logs.map { LogRecord($0) })

        let root: [String: Any] = [
            "format": format,
            "version": version,
            "exportedAt": ISO8601DateFormatter().string(from: Date()),
            // Same encoding as cloud sync, so a new Word field only needs adding there.
            "words": words.map { ["id": $0.id.uuidString, "fields": $0.toFirestoreFields()] as [String: Any] },
            "reviews": try JSONSerialization.jsonObject(with: logData)
        ]
        return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
    }

    // MARK: Import

    /// Merges a backup. Nothing is deleted: missing words are added, and a word
    /// you already have changes only if the backup's copy is newer.
    static func restore(_ data: Data, context: ModelContext) throws -> Summary {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              root["format"] as? String == format,
              let entries = root["words"] as? [[String: Any]] else { throw BackupError.notABackup }
        guard (root["version"] as? Int ?? 1) <= version else { throw BackupError.newerVersion }

        let existing = try context.fetch(FetchDescriptor<Word>())
        var byID: [UUID: Word] = [:]
        var terms = Set<String>()
        for word in existing {
            byID[word.id] = word
            terms.insert(word.term.lowercased())
        }

        let uid = AuthManager.shared.uid
        let owner = uid.isEmpty ? "local_user" : uid
        var summary = Summary()

        for entry in entries {
            guard let idText = entry["id"] as? String, let id = UUID(uuidString: idText),
                  let fields = entry["fields"] as? [String: Any],
                  let term = FirestoreFields(fields).string("term") else {
                summary.skipped += 1
                continue
            }
            if let local = byID[id] {
                let backupDate = FirestoreFields(fields).date("updatedAt") ?? .distantPast
                // Backup dates have whole seconds, so ignore a sub-second difference.
                if backupDate.timeIntervalSince(local.updatedAt ?? .distantPast) >= 1 {
                    local.applyFirestore(fields)
                    local.lastSyncedAt = nil
                    summary.updated += 1
                } else {
                    summary.skipped += 1
                }
            } else if terms.contains(term.lowercased()) {
                summary.skipped += 1      // added by hand on this device already
            } else {
                let word = Word.fromFirestore(id: id, uid: owner, fields: fields)
                word.lastSyncedAt = nil   // so cloud sync, if used, uploads it
                context.insert(word)
                byID[id] = word
                terms.insert(term.lowercased())
                summary.added += 1
            }
        }

        try restoreReviews(root["reviews"], context: context)
        try context.save()
        return summary
    }

    private static func restoreReviews(_ json: Any?, context: ModelContext) throws {
        guard let json = json as? [[String: Any]] else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let records = try decoder.decode([LogRecord].self, from: JSONSerialization.data(withJSONObject: json))
        var have = Set(try context.fetch(FetchDescriptor<ReviewLog>()).map(\.id))
        for record in records where have.insert(record.id).inserted {
            context.insert(record.makeLog())
        }
    }

    // MARK: Review history

    /// `ReviewLog` is a SwiftData model, so it's copied to a plain type to encode.
    private struct LogRecord: Codable {
        var id: UUID
        var wordID: UUID
        var term: String
        var rating: Int
        var reviewedAt: Date
        var studyDayKey: String
        var phaseBefore: String
        var wasNew: Bool
        var elapsedDays: Int
        var scheduledDays: Int
        var stability: Double
        var difficulty: Double
        var durationMs: Int

        init(_ log: ReviewLog) {
            id = log.id
            wordID = log.wordID
            term = log.term
            rating = log.rating
            reviewedAt = log.reviewedAt
            studyDayKey = log.studyDayKey
            phaseBefore = log.phaseBefore
            wasNew = log.wasNew
            elapsedDays = log.elapsedDays
            scheduledDays = log.scheduledDays
            stability = log.stability
            difficulty = log.difficulty
            durationMs = log.durationMs
        }

        func makeLog() -> ReviewLog {
            let log = ReviewLog(wordID: wordID, term: term, rating: rating, reviewedAt: reviewedAt,
                                studyDayKey: studyDayKey, phaseBefore: phaseBefore, wasNew: wasNew,
                                elapsedDays: elapsedDays, scheduledDays: scheduledDays,
                                stability: stability, difficulty: difficulty, durationMs: durationMs)
            log.id = id
            return log
        }
    }
}

/// Lets SwiftUI's file exporter write the backup.
nonisolated struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
