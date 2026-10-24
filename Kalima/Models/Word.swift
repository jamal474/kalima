import Foundation
import SwiftData
import SwiftUI

@Model
final class Word {
    @Attribute(.unique) var id: UUID
    var userId: String
    var term: String
    var partOfSpeech: String
    var phoneticSpelling: String?
    var pronunciationUrl: URL?

    // Linguistic Data
    var meaning: String
    var examples: [String]
    /// Real synonyms (from the AI enrichment). Older words stored word *forms* here;
    /// `LegacyMigration` moves those into `forms`.
    var synonyms: [String]
    var antonyms: [String]
    var detailedMeanings: [MeaningDetails]?

    // Categorization
    var deck: Deck?

    var mnemonics: String?
    var personalMnemonics: [MnemonicItem]?
    var fetchedMnemonics: [MnemonicItem]?
    var tags: [String]
    var isFavorite: Bool

    // Learning Status
    var srsData: SRSData
    var createdAt: Date
    var lastSyncedAt: Date?

    // ── Added in v2 (all optional so SwiftData migrates the existing store) ──
    /// Inflected forms from the dictionary ("obfuscated", "obfuscating").
    var forms: [String]?
    /// Morphemes: prefix / root / suffix with their meanings.
    var roots: [RootPart]?
    /// Other common English words that share the main root.
    var rootFamily: [String]?
    /// One-line origin story (dictionary etymology, cleaned up).
    var etymology: String?
    /// The GRE-relevant sense in a few words.
    var keySense: String?
    /// A GRE-style sentence whose context clues reveal the meaning.
    var contextSentence: String?
    /// Shared theme for GRE synonym sets ("praise", "stubborn") — powers Meaning groups.
    var meaningGroup: String?
    /// The mnemonic the user chose to see on the review card.
    var preferredMnemonic: String?
    var enrichedAt: Date?
    var updatedAt: Date?

    init(id: UUID? = nil, userId: String = "local_user", term: String, partOfSpeech: String, phoneticSpelling: String? = nil, pronunciationUrl: URL? = nil, meaning: String, examples: [String] = [], synonyms: [String] = [], antonyms: [String] = [], detailedMeanings: [MeaningDetails]? = nil, mnemonics: String? = nil, personalMnemonics: [MnemonicItem]? = nil, fetchedMnemonics: [MnemonicItem]? = nil, tags: [String] = [], deck: Deck? = nil, isFavorite: Bool = false, srsData: SRSData = SRSData(), createdAt: Date = Date(), lastSyncedAt: Date? = nil, forms: [String]? = [], roots: [RootPart]? = nil, rootFamily: [String]? = nil, etymology: String? = nil, keySense: String? = nil, contextSentence: String? = nil, meaningGroup: String? = nil, preferredMnemonic: String? = nil, enrichedAt: Date? = nil, updatedAt: Date? = Date()) {
        self.id = id ?? UUID()
        self.userId = userId
        self.term = term
        self.partOfSpeech = partOfSpeech
        self.phoneticSpelling = phoneticSpelling
        self.pronunciationUrl = pronunciationUrl
        self.meaning = meaning
        self.examples = examples
        self.synonyms = synonyms
        self.antonyms = antonyms
        self.detailedMeanings = detailedMeanings
        self.mnemonics = mnemonics
        self.personalMnemonics = personalMnemonics
        self.fetchedMnemonics = fetchedMnemonics
        self.tags = tags
        self.deck = deck
        self.isFavorite = isFavorite
        self.srsData = srsData
        self.createdAt = createdAt
        self.lastSyncedAt = lastSyncedAt
        self.forms = forms
        self.roots = roots
        self.rootFamily = rootFamily
        self.etymology = etymology
        self.keySense = keySense
        self.contextSentence = contextSentence
        self.meaningGroup = meaningGroup
        self.preferredMnemonic = preferredMnemonic
        self.enrichedAt = enrichedAt
        self.updatedAt = updatedAt
    }

    /// Call after any local change so the next sync uploads this word.
    func touch() { updatedAt = Date() }

    var needsUpload: Bool {
        guard let synced = lastSyncedAt else { return true }
        guard let updated = updatedAt else { return false }
        return updated > synced
    }
}

// MARK: - Display helpers

extension Word {
    /// The best single mnemonic to show on the review card.
    var bestMnemonic: MnemonicItem? {
        let all = (personalMnemonics ?? []) + (fetchedMnemonics ?? [])
        if let pinned = preferredMnemonic,
           let match = all.first(where: { $0.mnemonic == pinned }) {
            return match
        }
        if let personal = personalMnemonics?.first(where: { !$0.mnemonic.isEmpty }) { return personal }
        if let legacy = mnemonics, !legacy.isEmpty { return MnemonicItem(mnemonic: legacy, explanation: "") }
        return fetchedMnemonics?.first
    }

    /// "bene (well) + vol (wish) + -ent"
    var rootsSummary: String? {
        guard let roots, !roots.isEmpty else { return nil }
        return roots.map { $0.compact }.joined(separator: " + ")
    }

    /// The definition to lead with: the GRE sense if we have it, else the dictionary's first.
    var headlineMeaning: String {
        if let s = keySense, !s.isEmpty { return s }
        return meaning
    }

    var lapses: Int { srsData.lapses ?? 0 }

    /// Higher = harder. Combines FSRS difficulty, how often it was forgotten
    /// after being learned, and the most recent rating.
    var hardness: Double {
        let reps = srsData.reps ?? srsData.safeCCA
        guard reps > 0 || srsData.difficulty != nil else { return 0 }
        var score = srsData.difficulty ?? 5.0
        score += Double(lapses) * 1.5
        if let last = srsData.lastRating {
            if last == ReviewRating.again.rawValue { score += 1.5 }
            else if last == ReviewRating.hard.rawValue { score += 0.5 }
        }
        return score
    }

    /// Words you've struggled with — shown in the widget and the Hard filter.
    var isHard: Bool {
        if srsData.isNew { return false }
        let reps = srsData.reps ?? 1
        return lapses >= 2 || (reps >= 2 && hardness >= 8.0)
    }
}

/// Tracks precisely which queue and step a flashcard is in.
enum CardStatus: Equatable {
    /// The card has never been reviewed. Not yet in any queue.
    case new

    /// The card is in the initial learning phase.
    /// `step` is the index into the learning steps the card is currently at.
    case learning(step: Int)

    /// The card is in the main spaced repetition review queue.
    case review

    /// The card was failed during a review session and is being relearned.
    /// `step` is the index into the relearning steps.
    case relearning(step: Int)

    // MARK: - Display Helpers

    /// A human-readable label suitable for display in the UI.
    var displayName: String {
        switch self {
        case .new:               return "New"
        case .learning:          return "Learning"
        case .review:            return "Review"
        case .relearning:        return "Relearning"
        }
    }

    /// Colour pair for the status tag (see Theme.swift).
    var tone: Tone {
        switch self {
        case .new:        return .blue
        case .learning:   return .orange
        case .review:     return .green
        case .relearning: return .red
        }
    }

    // MARK: - Firestore Serialisation

    /// Encodes the status as a flat string for Firestore storage.
    /// Examples: "new", "learning_0", "review", "relearning_1"
    var firestoreValue: String {
        switch self {
        case .new:                  return "new"
        case .learning(let step):   return "learning_\(step)"
        case .review:               return "review"
        case .relearning(let step): return "relearning_\(step)"
        }
    }

    /// Decodes a Firestore string back to a CardStatus.
    init(firestoreValue: String) {
        switch firestoreValue {
        case "new":                                  self = .new
        case "review", "reviewing":                  self = .review
        case let s where s.hasPrefix("learning_"):
            let step = Int(s.dropFirst("learning_".count)) ?? 0
            self = .learning(step: step)
        case let s where s.hasPrefix("relearning_"):
            let step = Int(s.dropFirst("relearning_".count)) ?? 0
            self = .relearning(step: step)
        // Legacy mappings from the old LearningStatus enum
        case "learning":                             self = .learning(step: 0)
        case "graduated":                            self = .relearning(step: 0)
        default:                                     self = .new
        }
    }

    var phase: MemoryPhase {
        switch self {
        case .new:                 return .new
        case .learning(let s):     return .learning(step: s)
        case .review:              return .review
        case .relearning(let s):   return .relearning(step: s)
        }
    }

    init(phase: MemoryPhase) {
        switch phase {
        case .new:                 self = .new
        case .learning(let s):     self = .learning(step: s)
        case .review:              self = .review
        case .relearning(let s):   self = .relearning(step: s)
        }
    }
}

struct MeaningDetails: Codable, Hashable {
    var partOfSpeech: String
    var definitions: [String]
    var examples: [String]
}

struct MnemonicItem: Codable, Hashable {
    var mnemonic: String
    var explanation: String
    /// "sound-alike", "root", "story", "link", "hindi sound-alike" (AI ones only).
    var type: String? = nil
}

/// One morpheme of a word, e.g. `bene` (prefix) = "well", Latin.
struct RootPart: Codable, Hashable {
    var part: String
    var kind: String        // "prefix" | "root" | "suffix"
    var meaning: String
    var origin: String?

    /// "bene (well)"
    var compact: String {
        meaning.isEmpty ? part : "\(part) (\(meaning))"
    }

    /// The part with its hyphen: "ob-", "strep", "-ous".
    var display: String {
        let p = part.trimmingCharacters(in: .whitespaces)
        switch kind {
        case "prefix": return p.hasSuffix("-") ? p : p + "-"
        case "suffix": return p.hasPrefix("-") ? p : "-" + p
        default:       return p
        }
    }

    /// Normalised key used to group words into root families.
    var familyKey: String {
        part.lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "-– /"))
            .components(separatedBy: CharacterSet(charactersIn: "/,"))
            .first?
            .trimmingCharacters(in: .whitespaces) ?? part.lowercased()
    }
}

struct SRSData: Codable {
    var status: String?
    var nextReviewDate: Date?
    /// Days until the next review (0 while in learning steps).
    var interval: Int?
    /// Legacy SM-2 ease. Kept so old data can be converted and still syncs.
    var easeFactor: Double?
    var consecutiveCorrectAnswers: Int?

    // ── FSRS memory model (v2) ──
    /// Days until predicted recall falls to 90%.
    var stability: Double?
    /// 1 (easy) … 10 (very hard).
    var difficulty: Double?
    var lastReviewDate: Date?
    var reps: Int?
    /// Times forgotten after having been learned.
    var lapses: Int?
    /// Raw value of the last `ReviewRating`.
    var lastRating: Int?

    // Computed property for typed access to the status
    var cardStatus: CardStatus {
        get { CardStatus(firestoreValue: status ?? "new") }
        set { status = newValue.firestoreValue }
    }

    /// True when the card has never been reviewed.
    var isNew: Bool {
        if case .new = cardStatus { return true }
        return false
    }

    init(status: CardStatus = .new, nextReviewDate: Date = Date(), interval: Int = 0, easeFactor: Double = 2.5, consecutiveCorrectAnswers: Int = 0) {
        self.status = status.firestoreValue
        self.nextReviewDate = nextReviewDate
        self.interval = interval
        self.easeFactor = easeFactor
        self.consecutiveCorrectAnswers = consecutiveCorrectAnswers
    }

    var safeInterval: Int {
        get { interval ?? 0 }
        set { interval = newValue }
    }

    var safeEaseFactor: Double {
        get { easeFactor ?? 2.5 }
        set { easeFactor = newValue }
    }

    var safeCCA: Int {
        get { consecutiveCorrectAnswers ?? 0 }
        set { consecutiveCorrectAnswers = newValue }
    }
}
