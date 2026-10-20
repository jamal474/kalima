import Foundation

struct MWDictionaryResponse: Codable {
    let id: String
    let word: String
    let phonetic: String?
    let audioURL: URL?
    let partOfSpeech: String
    let stems: [String]
    let shortDefinitions: [String]
    let examples: [String]
    /// Cleaned etymology text, e.g. "Latin benevolent-, from bene well + volent-, volens wishing".
    var etymology: String? = nil
    /// Synonyms from the dictionary's synonym paragraph (or Free Dictionary's lists).
    var synonyms: [String] = []
    var antonyms: [String] = []
}

/// Everything one dictionary lookup returns.
struct DictionaryLookup {
    var entries: [MWDictionaryResponse]
    var source: String

    var etymology: String? { entries.compactMap(\.etymology).first { !$0.isEmpty } }
    var synonyms: [String] { orderedUnique(entries.flatMap(\.synonyms)) }
    var antonyms: [String] { orderedUnique(entries.flatMap(\.antonyms)) }

    var senses: [MeaningDetails] {
        entries.map { MeaningDetails(partOfSpeech: $0.partOfSpeech, definitions: $0.shortDefinitions, examples: $0.examples) }
    }
}

func orderedUnique(_ items: [String]) -> [String] {
    var seen = Set<String>()
    var out: [String] = []
    for item in items {
        let key = item.lowercased().trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, !seen.contains(key) else { continue }
        seen.insert(key)
        out.append(item.trimmingCharacters(in: .whitespaces))
    }
    return out
}
