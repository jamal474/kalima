import Foundation
import SwiftData
import SwiftUI

@MainActor
@Observable
class AddWordViewModel {
    var searchQuery: String = ""
    var isSearching: Bool = false
    var errorMessage: String? = nil
    var suggestions: [String] = []

    var lookup: DictionaryLookup? = nil
    var searchResults: [MWDictionaryResponse] = []

    // AI enrichment (mnemonics + roots + synonyms + sentence)
    var enrichment: WordEnrichment? = nil
    var isEnriching: Bool = false
    var enrichmentNote: String? = nil
    var rateLimitMessage: String? = nil   // Non-nil when the AI hits a rate limit
    var pinnedMnemonic: String? = nil

    // User edits
    var mnemonicText: String = ""
    var mnemonicDescription: String = ""
    var tags: String = ""

    private var searchToken = UUID()

    var fetchedMnemonics: [MnemonicItem] { enrichment?.mnemonics ?? [] }

    func searchWord() async {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        let token = UUID()
        searchToken = token
        isSearching = true
        errorMessage = nil
        rateLimitMessage = nil
        enrichmentNote = nil
        suggestions = []
        lookup = nil
        searchResults = []
        enrichment = nil
        isEnriching = false
        pinnedMnemonic = nil

        do {
            let result = try await DictionaryService.shared.lookup(query)
            guard token == searchToken else { return }
            lookup = result
            searchResults = result.entries
            isSearching = false
            await enrich(token: token)
        } catch DictionaryError.suggestions(let list) {
            guard token == searchToken else { return }
            suggestions = list
            errorMessage = "No exact match for “\(query)”."
            isSearching = false
        } catch {
            guard token == searchToken else { return }
            errorMessage = error.localizedDescription
            isSearching = false
        }
    }

    func useSuggestion(_ word: String) async {
        searchQuery = word
        await searchWord()
    }

    /// Asks the AI for fresh mnemonics (avoiding the ones shown now).
    func regenerate() async {
        await enrich(token: searchToken, regenerate: true)
    }

    private func enrich(token: UUID, regenerate: Bool = false) async {
        guard let first = searchResults.first else { return }
        guard WordEnrichmentService.shared.isConfigured else {
            enrichmentNote = "Add a free Groq or Gemini key in Settings to get mnemonics and root words."
            return
        }
        isEnriching = true
        rateLimitMessage = nil
        enrichmentNote = nil
        let senses = searchResults.map {
            MeaningDetails(partOfSpeech: $0.partOfSpeech, definitions: $0.shortDefinitions, examples: $0.examples)
        }
        let avoid = regenerate ? fetchedMnemonics.map(\.mnemonic) : []
        do {
            let result = try await WordEnrichmentService.shared.enrich(
                term: first.word, senses: senses, dictionaryEtymology: lookup?.etymology,
                personalMnemonic: mnemonicText, avoid: avoid)
            guard token == searchToken else { return }
            enrichment = result
            pinnedMnemonic = nil
        } catch GeminiError.rateLimited(let retryAfter) {
            guard token == searchToken else { return }
            rateLimitMessage = "Mnemonics will be ready if you try again in \(retryAfter)."
        } catch {
            guard token == searchToken else { return }
            enrichmentNote = "Couldn't generate mnemonics: \(error.localizedDescription)"
            print("Enrichment failed (non-fatal): \(error)")
        }
        isEnriching = false
    }

    func togglePin(_ item: MnemonicItem) {
        pinnedMnemonic = pinnedMnemonic == item.mnemonic ? nil : item.mnemonic
    }

    @discardableResult
    func saveWord(context: ModelContext) -> Word? {
        let tagsArray = tags.components(separatedBy: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let personal: [MnemonicItem]? = (mnemonicText.isEmpty && mnemonicDescription.isEmpty)
            ? nil : [MnemonicItem(mnemonic: mnemonicText, explanation: mnemonicDescription)]

        guard let newWord = WordFactory.make(entries: searchResults, etymology: lookup?.etymology,
                                             enrichment: enrichment, personal: personal,
                                             pinnedMnemonic: pinnedMnemonic, tags: tagsArray) else { return nil }
        let auth = AuthManager.shared

        context.insert(newWord)
        try? context.save()

        // Background Cloud Sync
        if auth.isLoggedIn {
            Task {
                do {
                    try await FirebaseService.shared.uploadWord(word: newWord, uid: auth.uid, idToken: auth.idToken)
                } catch {
                    print("Cloud async upload failed: \(error)")
                }
            }
        }
        WidgetPublisher.publish(context: context)

        // Saved before the AI finished (or it hit the free limit)? Finish in the
        // background so the GRE sense, roots and mnemonics still land on the word.
        if enrichment == nil && WordEnrichmentService.shared.isConfigured {
            EnrichmentBackfill.shared.start(context: context)
        }

        // Reset local state after save completes
        searchQuery = ""
        searchResults = []
        lookup = nil
        enrichment = nil
        pinnedMnemonic = nil
        mnemonicText = ""
        mnemonicDescription = ""
        tags = ""
        return newWord
    }
}
