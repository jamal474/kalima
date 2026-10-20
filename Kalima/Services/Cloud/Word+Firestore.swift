import Foundation

/// Firestore REST "fields" encoding/decoding for `Word`.
/// Every Word property is stored so a fresh install can restore everything.
extension Word {

    // MARK: - Encode

    func toFirestoreFields() -> [String: Any] {
        let iso = ISO8601DateFormatter()

        var fields: [String: Any] = [
            "term":         ["stringValue": term],
            "meaning":      ["stringValue": meaning],
            "partOfSpeech": ["stringValue": partOfSpeech],
            "userId":       ["stringValue": userId],
            "isFavorite":   ["booleanValue": isFavorite],
            "createdAt":    ["timestampValue": iso.string(from: createdAt)],
            "updatedAt":    ["timestampValue": iso.string(from: updatedAt ?? createdAt)]
        ]

        func string(_ value: String?) -> [String: Any]? {
            guard let value, !value.isEmpty else { return nil }
            return ["stringValue": value]
        }
        func stringArray(_ arr: [String]) -> [String: Any] {
            ["arrayValue": ["values": arr.map { ["stringValue": $0] }]]
        }
        func json<T: Encodable>(_ value: T?) -> [String: Any]? {
            guard let value,
                  let data = try? JSONEncoder().encode(value),
                  let text = String(data: data, encoding: .utf8) else { return nil }
            return ["stringValue": text]
        }

        fields["phoneticSpelling"] = string(phoneticSpelling)
        fields["pronunciationUrl"] = string(pronunciationUrl?.absoluteString)
        fields["etymology"]        = string(etymology)
        fields["keySense"]         = string(keySense)
        fields["contextSentence"]  = string(contextSentence)
        fields["meaningGroup"]     = string(meaningGroup)
        fields["preferredMnemonic"] = string(preferredMnemonic)
        if let enrichedAt { fields["enrichedAt"] = ["timestampValue": iso.string(from: enrichedAt)] }

        // Always written (even empty) so other devices see removals.
        fields["examples"]   = stringArray(examples)
        fields["synonyms"]   = stringArray(synonyms)
        fields["antonyms"]   = stringArray(antonyms)
        fields["tags"]       = stringArray(tags)
        fields["forms"]      = stringArray(forms ?? [])
        fields["rootFamily"] = stringArray(rootFamily ?? [])

        if let dm = detailedMeanings, !dm.isEmpty { fields["detailedMeanings"] = json(dm) }
        if let fm = fetchedMnemonics, !fm.isEmpty { fields["fetchedMnemonics"] = json(fm) }
        if let pm = personalMnemonics, !pm.isEmpty { fields["personalMnemonics"] = json(pm) }
        if let roots, !roots.isEmpty { fields["roots"] = json(roots) }

        var srs: [String: Any] = [
            "status":         ["stringValue":    srsData.status ?? "new"],
            "nextReviewDate": ["timestampValue": iso.string(from: srsData.nextReviewDate ?? Date())],
            "interval":       ["integerValue":   "\(srsData.interval ?? 0)"],
            "easeFactor":     ["doubleValue":    srsData.easeFactor ?? 2.5],
            "consecutiveCorrectAnswers": ["integerValue": "\(srsData.consecutiveCorrectAnswers ?? 0)"]
        ]
        if let s = srsData.stability       { srs["stability"]  = ["doubleValue": s] }
        if let d = srsData.difficulty      { srs["difficulty"] = ["doubleValue": d] }
        if let l = srsData.lastReviewDate  { srs["lastReviewDate"] = ["timestampValue": iso.string(from: l)] }
        if let r = srsData.reps            { srs["reps"]       = ["integerValue": "\(r)"] }
        if let l = srsData.lapses          { srs["lapses"]     = ["integerValue": "\(l)"] }
        if let r = srsData.lastRating      { srs["lastRating"] = ["integerValue": "\(r)"] }
        fields["srsData"] = ["mapValue": ["fields": srs]]

        return fields
    }

    // MARK: - Decode

    /// Builds a new Word from a Firestore document's fields.
    static func fromFirestore(id: UUID, uid: String, fields: [String: Any]) -> Word {
        let f = FirestoreFields(fields)
        let word = Word(
            id: id,
            userId: uid,
            term: f.string("term") ?? "",
            partOfSpeech: f.string("partOfSpeech") ?? "",
            meaning: f.string("meaning") ?? "",
            createdAt: f.date("createdAt") ?? Date(),
            lastSyncedAt: Date()
        )
        word.applyFirestore(f)
        return word
    }

    /// Overwrites this word with the cloud copy (used when the cloud is newer).
    func applyFirestore(_ fields: [String: Any]) {
        applyFirestore(FirestoreFields(fields))
    }

    private func applyFirestore(_ f: FirestoreFields) {
        if let v = f.string("term"), !v.isEmpty { term = v }
        if let v = f.string("meaning") { meaning = v }
        if let v = f.string("partOfSpeech") { partOfSpeech = v }
        phoneticSpelling = f.string("phoneticSpelling")
        pronunciationUrl = f.string("pronunciationUrl").flatMap { URL(string: $0) }
        isFavorite = f.bool("isFavorite")
        examples = f.stringArray("examples") ?? []
        antonyms = f.stringArray("antonyms") ?? []
        tags = f.stringArray("tags") ?? []

        // v1 documents have no "forms": their "synonyms" were really word forms.
        if let forms = f.stringArray("forms") {
            self.forms = forms
            synonyms = f.stringArray("synonyms") ?? []
        } else {
            self.forms = f.stringArray("synonyms") ?? []
            synonyms = []
        }

        detailedMeanings  = f.decode("detailedMeanings", as: [MeaningDetails].self)
        fetchedMnemonics  = f.decode("fetchedMnemonics", as: [MnemonicItem].self)
        personalMnemonics = f.decode("personalMnemonics", as: [MnemonicItem].self)
        roots             = f.decode("roots", as: [RootPart].self)
        rootFamily        = f.stringArray("rootFamily")
        etymology         = f.string("etymology")
        keySense          = f.string("keySense")
        contextSentence   = f.string("contextSentence")
        meaningGroup      = f.string("meaningGroup")
        preferredMnemonic = f.string("preferredMnemonic")
        enrichedAt        = f.date("enrichedAt")
        updatedAt         = f.date("updatedAt") ?? updatedAt

        if let srsFields = f.map("srsData") {
            let s = FirestoreFields(srsFields)
            var srs = SRSData()
            srs.status = s.string("status") ?? "new"
            srs.interval = s.int("interval") ?? 0
            srs.easeFactor = s.double("easeFactor") ?? 2.5
            srs.consecutiveCorrectAnswers = s.int("consecutiveCorrectAnswers") ?? 0
            srs.nextReviewDate = s.date("nextReviewDate") ?? Date()
            srs.stability = s.double("stability")
            srs.difficulty = s.double("difficulty")
            srs.lastReviewDate = s.date("lastReviewDate")
            srs.reps = s.int("reps")
            srs.lapses = s.int("lapses")
            srs.lastRating = s.int("lastRating")
            srsData = srs
        }
    }
}

/// Small typed reader over Firestore's `{"stringValue": …}` wrappers.
struct FirestoreFields {
    let raw: [String: Any]
    init(_ raw: [String: Any]) { self.raw = raw }

    private func value(_ key: String) -> [String: Any]? { raw[key] as? [String: Any] }

    func string(_ key: String) -> String? {
        guard let s = value(key)?["stringValue"] as? String, !s.isEmpty else { return nil }
        return s
    }
    func bool(_ key: String) -> Bool { value(key)?["booleanValue"] as? Bool ?? false }
    func int(_ key: String) -> Int? {
        if let s = value(key)?["integerValue"] as? String { return Int(s) }
        if let i = value(key)?["integerValue"] as? Int { return i }
        return nil
    }
    func double(_ key: String) -> Double? {
        if let d = value(key)?["doubleValue"] as? Double { return d }
        if let s = value(key)?["integerValue"] as? String { return Double(s) }
        return nil
    }
    func date(_ key: String) -> Date? {
        guard let s = value(key)?["timestampValue"] as? String else { return nil }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return iso.date(from: s)
    }
    func stringArray(_ key: String) -> [String]? {
        guard let arr = value(key)?["arrayValue"] as? [String: Any] else { return nil }
        let values = arr["values"] as? [[String: Any]] ?? []
        return values.compactMap { $0["stringValue"] as? String }
    }
    func map(_ key: String) -> [String: Any]? {
        (value(key)?["mapValue"] as? [String: Any])?["fields"] as? [String: Any]
    }
    func decode<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        guard let text = string(key), let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
