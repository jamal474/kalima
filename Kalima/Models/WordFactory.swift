import Foundation

/// Builds a `Word` from a dictionary lookup (+ optional AI enrichment).
/// Shared by the Add Word sheet and the GRE list importer.
enum WordFactory {

    static func make(entries: [MWDictionaryResponse],
                     etymology: String?,
                     enrichment: WordEnrichment?,
                     personal: [MnemonicItem]? = nil,
                     pinnedMnemonic: String? = nil,
                     tags: [String] = []) -> Word? {
        guard let first = entries.first else { return nil }
        let headword = first.word.lowercased()

        let partsOfSpeech = orderedUnique(entries.map(\.partOfSpeech)).joined(separator: ", ")
        let primaryMeaning = entries.flatMap(\.shortDefinitions).first ?? "No definition available"
        let forms = orderedUnique(entries.flatMap(\.stems)).filter { $0.lowercased() != headword }
        let details = entries.map {
            MeaningDetails(partOfSpeech: $0.partOfSpeech, definitions: $0.shortDefinitions, examples: $0.examples)
        }
        let synonyms = Array(orderedUnique(entries.flatMap(\.synonyms) + (enrichment?.synonyms ?? []))
            .filter { $0.lowercased() != headword }
            .prefix(8))
        let antonyms = Array(orderedUnique(entries.flatMap(\.antonyms) + (enrichment?.antonyms ?? [])).prefix(5))
        let mnemonics = enrichment?.mnemonics ?? []

        let auth = AuthManager.shared
        return Word(
            userId: auth.uid.isEmpty ? "local_user" : auth.uid,
            term: first.word,
            partOfSpeech: partsOfSpeech,
            phoneticSpelling: first.phonetic,
            pronunciationUrl: first.audioURL,
            meaning: primaryMeaning,
            examples: entries.flatMap(\.examples),
            synonyms: synonyms,
            antonyms: antonyms,
            detailedMeanings: details,
            mnemonics: nil,
            personalMnemonics: personal,
            fetchedMnemonics: mnemonics.isEmpty ? nil : mnemonics,
            tags: tags,
            srsData: SRSData(status: .new, nextReviewDate: Date(), interval: 0, easeFactor: 2.5, consecutiveCorrectAnswers: 0),
            forms: forms,
            roots: enrichment?.roots,
            rootFamily: enrichment?.rootFamily,
            etymology: enrichment?.etymology ?? etymology,
            keySense: enrichment?.keySense,
            contextSentence: enrichment?.sentence,
            meaningGroup: enrichment?.meaningGroup,
            preferredMnemonic: pinnedMnemonic,
            enrichedAt: enrichment == nil ? nil : Date()
        )
    }
}
