import Foundation

/// What one AI call returns for a word.
struct WordEnrichment: Decodable {
    var keySense: String?
    var meaningGroup: String?
    var roots: [RootPart]?
    var etymology: String?
    var rootFamily: [String]?
    var mnemonics: [MnemonicItem]?
    var sentence: String?
    var synonyms: [String]?
    var antonyms: [String]?

    /// Drops empty strings the model sometimes emits for "no value".
    func cleaned(term: String) -> WordEnrichment {
        var e = self
        e.roots = roots?
            .filter { !$0.part.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { RootPart(part: $0.part, kind: $0.kind.lowercased(), meaning: $0.meaning,
                            origin: ($0.origin ?? "").isEmpty ? nil : $0.origin) }
        e.rootFamily = rootFamily.map { orderedUnique($0).filter { $0.lowercased() != term.lowercased() } }
        e.mnemonics = mnemonics?.filter { !$0.mnemonic.trimmingCharacters(in: .whitespaces).isEmpty }
        e.synonyms = synonyms.map { orderedUnique($0).filter { $0.lowercased() != term.lowercased() } }
        e.antonyms = antonyms.map { orderedUnique($0) }
        if keySense?.trimmingCharacters(in: .whitespaces).isEmpty == true { e.keySense = nil }
        e.meaningGroup = meaningGroup.map { $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
        if e.meaningGroup?.isEmpty == true { e.meaningGroup = nil }
        if etymology?.trimmingCharacters(in: .whitespaces).isEmpty == true { e.etymology = nil }
        if sentence?.trimmingCharacters(in: .whitespaces).isEmpty == true { e.sentence = nil }
        return e
    }
}

/// Generates mnemonics, root breakdown, root family, synonyms and a GRE-style
/// sentence in ONE request (fewer free-tier calls than separate prompts).
///
/// Quality levers vs v1:
/// • The model sees every dictionary sense + the dictionary's etymology, so it
///   targets the GRE sense and doesn't invent fake roots.
/// • Mnemonics are typed (sound-alike / root / story / link) and must pass
///   explicit rules — e.g. the sound-alike must really sound alike when spoken.
/// • It brainstorms privately and returns only the 3 strongest, best first.
/// • Strict JSON-schema output, so parsing doesn't break on stray text.
final class WordEnrichmentService {
    static let shared = WordEnrichmentService()
    private init() {}

    var isConfigured: Bool { GroqService.shared.hasKey || GeminiService.shared.hasKey }

    // MARK: - Public

    func enrich(term: String,
                senses: [MeaningDetails],
                dictionaryEtymology: String?,
                personalMnemonic: String? = nil,
                avoid: [String] = []) async throws -> WordEnrichment {
        guard isConfigured else {
            throw GeminiError.apiError("Add a free Groq or Gemini key in Settings to generate mnemonics and roots.")
        }

        let system = Self.systemPrompt(allowHindi: StudySettings.allowHindiUrduMnemonics)
        let user = Self.userPrompt(term: term, senses: senses, etymology: dictionaryEtymology,
                                   personalMnemonic: personalMnemonic, avoid: avoid)

        var rateLimit: String? = nil
        var lastError: Error? = nil

        if GroqService.shared.hasKey {
            do {
                let text = try await GroqService.shared.completeJSON(
                    system: system, user: user, schemaName: "word_enrichment", schema: Self.openAISchema)
                return try Self.decode(text).cleaned(term: term)
            } catch GeminiError.rateLimited(let after) {
                rateLimit = after
                print("Groq rate-limited (\(after)) — falling back to Gemini")
            } catch {
                lastError = error
                print("Groq enrichment failed: \(error.localizedDescription) — falling back to Gemini")
            }
        }

        if GeminiService.shared.hasKey {
            do {
                let text = try await GeminiService.shared.completeJSON(
                    system: system, user: user, schema: Self.geminiSchema)
                return try Self.decode(text).cleaned(term: term)
            } catch GeminiError.rateLimited(let after) {
                rateLimit = after
            } catch {
                lastError = error
            }
        }

        if let rateLimit { throw GeminiError.rateLimited(retryAfter: rateLimit) }
        throw lastError ?? GeminiError.unprocessableData
    }

    /// Re-enriches a saved word (used by "Regenerate" and the backfill).
    func enrich(word: Word, avoidCurrent: Bool = false) async throws {
        var etymology: String? = nil
        var dictionarySynonyms: [String] = []
        if let lookup = try? await DictionaryService.shared.lookup(word.term) {
            etymology = lookup.etymology
            dictionarySynonyms = lookup.synonyms
        }
        let senses = word.detailedMeanings ?? [MeaningDetails(partOfSpeech: word.partOfSpeech,
                                                             definitions: [word.meaning],
                                                             examples: Array(word.examples.prefix(1)))]
        let avoid = avoidCurrent ? (word.fetchedMnemonics ?? []).map(\.mnemonic) : []
        let result = try await enrich(term: word.term, senses: senses, dictionaryEtymology: etymology,
                                      personalMnemonic: word.personalMnemonics?.first?.mnemonic,
                                      avoid: avoid)
        apply(result, dictionaryEtymology: etymology, dictionarySynonyms: dictionarySynonyms, to: word)
    }

    func apply(_ e: WordEnrichment, dictionaryEtymology: String?, dictionarySynonyms: [String], to word: Word) {
        if let roots = e.roots { word.roots = roots }
        if let family = e.rootFamily { word.rootFamily = family }
        word.etymology = e.etymology ?? dictionaryEtymology ?? word.etymology
        if let sense = e.keySense { word.keySense = sense }
        if let group = e.meaningGroup { word.meaningGroup = group }
        if let sentence = e.sentence { word.contextSentence = sentence }
        if let mnemonics = e.mnemonics, !mnemonics.isEmpty {
            // Keep the pin only if it still exists (or it's a personal one).
            let personal = (word.personalMnemonics ?? []).map(\.mnemonic)
            if let pinned = word.preferredMnemonic, !personal.contains(pinned) { word.preferredMnemonic = nil }
            word.fetchedMnemonics = mnemonics
        }
        let syns = orderedUnique(dictionarySynonyms + (e.synonyms ?? []))
        if !syns.isEmpty { word.synonyms = Array(syns.prefix(8)) }
        if let ants = e.antonyms, !ants.isEmpty { word.antonyms = Array(ants.prefix(5)) }
        word.enrichedAt = Date()
        word.touch()
    }

    // MARK: - Prompt

    static func systemPrompt(allowHindi: Bool) -> String {
        let types = allowHindi
            ? "\"sound-alike\", \"root\", \"story\", \"link\", \"hindi sound-alike\""
            : "\"sound-alike\", \"root\", \"story\", \"link\""
        let hindi = allowHindi ? """

        The learner also speaks Hindi/Urdu. One mnemonic MAY be a "hindi sound-alike" that uses a common \
        Hindi/Urdu word (in Latin script) when it gives a clearly stronger sound link than any English word. \
        Translate the Hindi word in the explanation.
        """ : ""

        return """
        You are a GRE verbal coach and etymologist. You write memory aids for an advanced English learner \
        preparing for the GRE (Text Completion and Sentence Equivalence). Reply with JSON only, matching the schema.

        Fields:
        - keySense: the meaning the GRE tests, at most 12 plain words. If the word has several senses, pick the one \
        most common in GRE passages.
        - meaningGroup: the theme this word shares with its GRE synonyms, so the learner can study synonym sets \
        together. Pick the closest from this list, or write a new 1–3 word lowercase theme only if none fits: \
        \(meaningGroups).
        - roots: the word's real morphemes in order (prefix, root, suffix), each with its meaning and origin language \
        (Latin, Greek, Old English, Old French…). Treat the dictionary etymology as ground truth. Include a suffix only \
        when it adds meaning (e.g. -ous "full of"). If the word has no useful roots (eponym, borrowing, imitative), \
        return [] and explain the origin in etymology. Never invent an etymology.
        - etymology: one short sentence showing how the parts add up to today's meaning, \
        e.g. "bene 'well' + volent 'wishing' → wishing others well".
        - rootFamily: 3–6 common English words that share the main root, easiest first, not the word itself. \
        [] if roots is [].
        - mnemonics: exactly 3, strongest first, each a different type from: \(types).
          • sound-alike: split the word into spoken chunks and tie them to familiar words that truly sound like \
        them when said aloud. Show the split in the explanation, e.g. "ob-STREP-er-ous → obstruct + rope".
          • root: built from the real roots above (only when roots is not empty).
          • story: one vivid, concrete, slightly absurd scene — someone doing something — that acts out the meaning \
        and ideally contains the sound-alike.
          • link: connect to something the learner already knows: a simpler related word, a famous character, a brand.
          Rules: mnemonic at most 14 words; explanation at most 25 words and must say how it maps to keySense; \
        never rely on spelling-only rhymes; drop any idea where the sound link is a stretch. Privately draft at least \
        6 candidates, then output only the 3 strongest.
        - sentence: one GRE-style sentence (18–30 words) using the word, where a context clue (contrast, cause, \
        restatement) reveals its meaning.
        - synonyms: up to 5 GRE-level synonyms for keySense (useful for Sentence Equivalence). antonyms: up to 3.
        \(hindi)
        """
    }

    /// Common GRE synonym-set themes. A fixed list keeps groups consistent across words.
    static let meaningGroups = [
        "praise", "criticize", "scold", "flatter", "stubborn", "yielding", "talkative", "reserved", "secretive",
        "frank", "lazy", "energetic", "generous", "stingy", "greedy", "arrogant", "humble", "servile",
        "rebellious", "obedient", "calm", "angry", "hostile", "friendly", "gloomy", "cheerful", "wise", "foolish",
        "naive", "deceptive", "insincere", "clear", "vague", "wordy", "concise", "temporary", "lasting",
        "beginner", "outdated", "abundant", "scarce", "excessive", "harmful", "soothing", "intensify", "lessen",
        "trite", "eccentric", "skilled", "clumsy", "cautious", "reckless", "support", "hinder", "confuse",
        "clarify", "showy", "plain", "disgrace", "reverence", "fearful", "brave", "diligent", "doubtful",
        "dogmatic", "impartial", "biased", "noisy", "lifeless", "exhaustive", "superficial", "contradict",
        "agree", "hasty", "dull", "lively", "corrupt", "virtuous", "poor", "wealthy", "authoritative"
    ].joined(separator: ", ")

    static func userPrompt(term: String, senses: [MeaningDetails], etymology: String?,
                           personalMnemonic: String?, avoid: [String]) -> String {
        var lines: [String] = ["Word: \(term)"]
        let senseLines = senses.flatMap { sense in
            sense.definitions.prefix(4).map { "- \(sense.partOfSpeech): \($0)" }
        }
        if !senseLines.isEmpty {
            lines.append("Dictionary senses:")
            lines.append(contentsOf: senseLines.prefix(10))
        }
        if let example = senses.flatMap(\.examples).first {
            lines.append("Dictionary example: \(example)")
        }
        lines.append("Dictionary etymology: \(etymology?.isEmpty == false ? etymology! : "not available — use your own knowledge, and return [] for roots if unsure")")
        if let personal = personalMnemonic, !personal.isEmpty {
            lines.append("The learner's own mnemonic (don't repeat it): \(personal)")
        }
        if !avoid.isEmpty {
            lines.append("Give fresh ideas — the learner didn't find these helpful:")
            lines.append(contentsOf: avoid.prefix(6).map { "- \($0)" })
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Schema

    /// OpenAI/Groq strict schema: every property required, no extras.
    static var openAISchema: [String: Any] {
        func str() -> [String: Any] { ["type": "string"] }
        func strArray() -> [String: Any] { ["type": "array", "items": str()] }
        let root: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["part", "kind", "meaning", "origin"],
            "properties": [
                "part": str(),
                "kind": ["type": "string", "enum": ["prefix", "root", "suffix"]],
                "meaning": str(),
                "origin": str()
            ]
        ]
        let mnemonic: [String: Any] = [
            "type": "object",
            "additionalProperties": false,
            "required": ["type", "mnemonic", "explanation"],
            "properties": ["type": str(), "mnemonic": str(), "explanation": str()]
        ]
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["keySense", "meaningGroup", "roots", "etymology", "rootFamily", "mnemonics", "sentence", "synonyms", "antonyms"],
            "properties": [
                "keySense": str(),
                "meaningGroup": str(),
                "roots": ["type": "array", "items": root],
                "etymology": str(),
                "rootFamily": strArray(),
                "mnemonics": ["type": "array", "items": mnemonic],
                "sentence": str(),
                "synonyms": strArray(),
                "antonyms": strArray()
            ]
        ]
    }

    /// Gemini's OpenAPI-subset schema (uppercase types, no additionalProperties).
    static var geminiSchema: [String: Any] {
        func str() -> [String: Any] { ["type": "STRING"] }
        func strArray() -> [String: Any] { ["type": "ARRAY", "items": str()] }
        let root: [String: Any] = [
            "type": "OBJECT",
            "required": ["part", "kind", "meaning", "origin"],
            "properties": ["part": str(), "kind": str(), "meaning": str(), "origin": str()]
        ]
        let mnemonic: [String: Any] = [
            "type": "OBJECT",
            "required": ["type", "mnemonic", "explanation"],
            "properties": ["type": str(), "mnemonic": str(), "explanation": str()]
        ]
        return [
            "type": "OBJECT",
            "required": ["keySense", "meaningGroup", "roots", "etymology", "rootFamily", "mnemonics", "sentence", "synonyms", "antonyms"],
            "properties": [
                "keySense": str(),
                "meaningGroup": str(),
                "roots": ["type": "ARRAY", "items": root],
                "etymology": str(),
                "rootFamily": strArray(),
                "mnemonics": ["type": "ARRAY", "items": mnemonic],
                "sentence": str(),
                "synonyms": strArray(),
                "antonyms": strArray()
            ]
        ]
    }

    // MARK: - Parsing

    static func decode(_ text: String) throws -> WordEnrichment {
        var cleaned = text
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start < end {
            cleaned = String(cleaned[start...end])
        }
        guard let data = cleaned.data(using: .utf8) else { throw GeminiError.unprocessableData }
        do {
            return try JSONDecoder().decode(WordEnrichment.self, from: data)
        } catch {
            print("Enrichment JSON decode failed: \(error)\nRaw: \(cleaned.prefix(400))")
            throw GeminiError.unprocessableData
        }
    }
}
