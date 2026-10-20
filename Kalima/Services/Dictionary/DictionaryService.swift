import Foundation

enum DictionaryError: Error, LocalizedError {
    case invalidURL
    case networkError(Error)
    case unprocessableData
    case wordNotFound
    case suggestions([String])

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "The URL provided was invalid."
        case .networkError(let error): return "Network error: \(error.localizedDescription)"
        case .unprocessableData: return "Failed to process the dictionary response."
        case .wordNotFound: return "We couldn't find a definition for that word."
        case .suggestions: return "No exact match. Did you mean one of these?"
        }
    }
}

/// Definitions, pronunciation, etymology and synonyms.
///
/// 1. Merriam-Webster Collegiate (free key, 1,000 lookups/day, non-commercial)
/// 2. Free Dictionary API (dictionaryapi.dev — no key) as a fallback when MW
///    has no key, is down, or doesn't know the word.
class DictionaryService {
    static let shared = DictionaryService()

    private var apiKey: String {
        if let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
           let key = dict["MW_API_KEY"] as? String, !key.isEmpty, key != "YOUR_API_KEY_HERE" {
            return key
        }
        return AuthManager.shared.merriamWebsterKey
    }
    private let baseURL = "https://www.dictionaryapi.com/api/v3/references/collegiate/json/"
    private let freeBaseURL = "https://api.dictionaryapi.dev/api/v2/entries/en/"

    private init() {}

    // MARK: - Public

    func lookup(_ rawWord: String) async throws -> DictionaryLookup {
        let word = rawWord.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var mwSuggestions: [String] = []

        if !apiKey.isEmpty {
            do {
                let entries = try await fetchMerriamWebster(word)
                return DictionaryLookup(entries: entries, source: "Merriam-Webster")
            } catch DictionaryError.suggestions(let list) {
                mwSuggestions = list
            } catch {
                print("MW lookup failed (\(error.localizedDescription)) — trying Free Dictionary")
            }
        }

        do {
            let entries = try await fetchFreeDictionary(word)
            return DictionaryLookup(entries: entries, source: "Free Dictionary")
        } catch {
            if !mwSuggestions.isEmpty { throw DictionaryError.suggestions(mwSuggestions) }
            throw error
        }
    }

    /// Kept for older call sites.
    func fetchWordDefinition(_ word: String) async throws -> [MWDictionaryResponse] {
        try await lookup(word).entries
    }

    // MARK: - Merriam-Webster

    private func fetchMerriamWebster(_ word: String) async throws -> [MWDictionaryResponse] {
        guard let encodedWord = word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: baseURL + encodedWord + "?key=\(apiKey)") else {
            throw DictionaryError.invalidURL
        }

        let (data, response) = try await URLSession.shared.data(from: url)

        if let httpResponse = response as? HTTPURLResponse {
            if httpResponse.statusCode == 404 { throw DictionaryError.wordNotFound }
            if !(200...299).contains(httpResponse.statusCode) {
                throw DictionaryError.networkError(NSError(domain: "HTTP", code: httpResponse.statusCode))
            }
        }

        let jsonArray = try JSONSerialization.jsonObject(with: data) as? [Any] ?? []

        // MW returns an array of strings (spelling suggestions) when there's no exact match.
        if let suggestions = jsonArray as? [String] {
            if suggestions.isEmpty { throw DictionaryError.wordNotFound }
            throw DictionaryError.suggestions(Array(suggestions.prefix(8)))
        }

        var parsedResponses: [MWDictionaryResponse] = []

        for element in jsonArray {
            guard let entry = element as? [String: Any],
                  let meta = entry["meta"] as? [String: Any],
                  let id = meta["id"] as? String else { continue }

            let cleanWord = id.components(separatedBy: ":").first ?? word
            let stems = meta["stems"] as? [String] ?? []
            let fl = entry["fl"] as? String ?? "unknown"
            let shortdefs = entry["shortdef"] as? [String] ?? []

            // Audio Extraction
            var phonetic: String? = nil
            var audioURL: URL? = nil
            if let hwi = entry["hwi"] as? [String: Any],
               let prs = hwi["prs"] as? [[String: Any]],
               let firstPrs = prs.first {
                phonetic = firstPrs["mw"] as? String
                if let sound = firstPrs["sound"] as? [String: Any], let audio = sound["audio"] as? String {
                    var subdir = String(audio.prefix(1))
                    if audio.hasPrefix("bix") { subdir = "bix" }
                    else if audio.hasPrefix("gg") { subdir = "gg" }
                    else if let first = audio.first, first.isNumber || first == "_" { subdir = "number" }
                    audioURL = URL(string: "https://media.merriam-webster.com/audio/prons/en/us/mp3/\(subdir)/\(audio).mp3")
                }
            }

            let examples = extractExamples(from: entry)

            var response = MWDictionaryResponse(
                id: id,
                word: cleanWord,
                phonetic: phonetic,
                audioURL: audioURL,
                partOfSpeech: fl,
                stems: stems,
                shortDefinitions: shortdefs,
                examples: examples
            )
            response.etymology = extractEtymology(from: entry)
            response.synonyms = extractSynonyms(from: entry, excluding: cleanWord)
            parsedResponses.append(response)
        }

        // Filter out phrasal matches (like "very high frequency" when searching "very")
        let filteredResponses = parsedResponses.filter { response in
            let lowercasedSearch = word.lowercased()
            if !lowercasedSearch.contains(" ") && response.word.contains(" ") {
                return false
            }
            return response.word.lowercased() == lowercasedSearch || response.stems.map { $0.lowercased() }.contains(lowercasedSearch)
        }

        if filteredResponses.isEmpty { throw DictionaryError.wordNotFound }
        return filteredResponses
    }

    /// `"et": [["text", "Latin {it}benevolent-{/it}, from {it}bene{/it} well + …"]]`
    private func extractEtymology(from entry: [String: Any]) -> String? {
        guard let et = entry["et"] as? [[Any]] else { return nil }
        let text = et.compactMap { pair -> String? in
            guard pair.count >= 2, (pair[0] as? String) == "text" else { return nil }
            return pair[1] as? String
        }.joined(separator: " ")
        let cleaned = Self.cleanMarkup(text)
        return cleaned.isEmpty ? nil : cleaned
    }

    /// Synonym paragraphs name the synonyms in small caps: `{sc}obscure{/sc}, {sc}vague{/sc} mean …`
    private func extractSynonyms(from entry: [String: Any], excluding headword: String) -> [String] {
        guard let syns = entry["syns"] as? [[String: Any]] else { return [] }
        var words: [String] = []
        for section in syns {
            guard let pt = section["pt"] as? [[Any]] else { continue }
            for chunk in pt where chunk.count >= 2 && (chunk[0] as? String) == "text" {
                guard let text = chunk[1] as? String,
                      let regex = try? NSRegularExpression(pattern: #"\{sc\}(.*?)\{/sc\}"#) else { continue }
                let range = NSRange(text.startIndex..., in: text)
                for match in regex.matches(in: text, range: range) {
                    if let r = Range(match.range(at: 1), in: text) {
                        words.append(String(text[r]))
                    }
                }
            }
        }
        return orderedUnique(words).filter { $0.lowercased() != headword.lowercased() }
    }

    private func extractExamples(from json: Any) -> [String] {
        var results: [String] = []
        if let dict = json as? [String: Any] {
            var handled = false
            if let visArray = dict["vis"] as? [[String: Any]] { // MW specific 'vis' block for examples
                for visNode in visArray {
                    if let t = visNode["t"] as? String { results.append(Self.cleanMarkup(t)) }
                }
                handled = true
            }
            if let quoteArray = dict["quotes"] as? [[String: Any]] { // MW specific 'quotes' block
                for quoteNode in quoteArray {
                    if let t = quoteNode["t"] as? String { results.append(Self.cleanMarkup(t)) }
                }
                handled = true
            }

            if !handled {
                for (key, value) in dict where key != "syns" && key != "et" {
                    results.append(contentsOf: extractExamples(from: value))
                }
            }
        } else if let array = json as? [Any] {
            for (index, element) in array.enumerated() {
                if let str = element as? String, (str == "vis" || str == "quotes"), index + 1 < array.count {
                    if let visArray = array[index + 1] as? [[String: Any]] {
                        for visNode in visArray {
                            if let t = visNode["t"] as? String { results.append(Self.cleanMarkup(t)) }
                        }
                    }
                } else {
                    results.append(contentsOf: extractExamples(from: element))
                }
            }
        }
        return results
    }

    /// Strips Merriam-Webster inline markup while keeping the readable text.
    static func cleanMarkup(_ text: String) -> String {
        var s = text
        // "more at …" cross-reference blocks add nothing on a phone screen.
        s = s.replacingOccurrences(of: #"\{ma\}.*?\{/ma\}"#, with: "", options: .regularExpression)
        // Link tokens keep their display text: {et_link|well:1|well} → well
        s = s.replacingOccurrences(of: #"\{(?:a_link|d_link|i_link|et_link|mat|sx|dxt)\|([^|}]*)[^}]*\}"#,
                                   with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: "{ldquo}", with: "“")
        s = s.replacingOccurrences(of: "{rdquo}", with: "”")
        s = s.replacingOccurrences(of: "{bc}", with: "")
        // Any remaining {tag} or {/tag}
        s = s.replacingOccurrences(of: #"\{[^}]*\}"#, with: "", options: .regularExpression)
        // Homograph numbers: "well:1" → "well"
        s = s.replacingOccurrences(of: #"([A-Za-z]):\d+"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " ,;—-"))
        return s
    }

    // MARK: - Free Dictionary API (no key)

    private func fetchFreeDictionary(_ word: String) async throws -> [MWDictionaryResponse] {
        guard let encoded = word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: freeBaseURL + encoded) else { throw DictionaryError.invalidURL }

        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 404 { throw DictionaryError.wordNotFound }
            if !(200...299).contains(http.statusCode) {
                throw DictionaryError.networkError(NSError(domain: "HTTP", code: http.statusCode))
            }
        }
        guard let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw DictionaryError.unprocessableData
        }

        var results: [MWDictionaryResponse] = []
        for (entryIndex, entry) in entries.enumerated() {
            let headword = (entry["word"] as? String) ?? word
            let phonetics = entry["phonetics"] as? [[String: Any]] ?? []
            let phonetic = (entry["phonetic"] as? String)
                ?? phonetics.compactMap { $0["text"] as? String }.first
            let audio = phonetics.compactMap { $0["audio"] as? String }.first { !$0.isEmpty }
            let audioURL = audio.flatMap { URL(string: $0.hasPrefix("//") ? "https:" + $0 : $0) }
            let origin = (entry["origin"] as? String).map { Self.cleanMarkup($0) }

            for (meaningIndex, meaning) in (entry["meanings"] as? [[String: Any]] ?? []).enumerated() {
                let pos = meaning["partOfSpeech"] as? String ?? "unknown"
                let defs = meaning["definitions"] as? [[String: Any]] ?? []
                let shortDefs = defs.prefix(4).compactMap { $0["definition"] as? String }
                let examples = defs.compactMap { $0["example"] as? String }
                var syns = meaning["synonyms"] as? [String] ?? []
                var ants = meaning["antonyms"] as? [String] ?? []
                for d in defs {
                    syns += d["synonyms"] as? [String] ?? []
                    ants += d["antonyms"] as? [String] ?? []
                }
                guard !shortDefs.isEmpty else { continue }
                var item = MWDictionaryResponse(
                    id: "\(headword)-\(entryIndex)-\(meaningIndex)",
                    word: headword,
                    phonetic: phonetic,
                    audioURL: audioURL,
                    partOfSpeech: pos,
                    stems: [],
                    shortDefinitions: shortDefs,
                    examples: examples
                )
                item.etymology = origin
                item.synonyms = orderedUnique(syns)
                item.antonyms = orderedUnique(ants)
                results.append(item)
            }
        }
        if results.isEmpty { throw DictionaryError.wordNotFound }
        return results
    }
}
