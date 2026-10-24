import SwiftUI
import SwiftData

struct WordDetailView: View {
    let word: Word

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allWords: [Word]

    @State private var isRegenerating = false
    @State private var regenerateError: String?
    @State private var showMnemonicEditor = false
    @State private var draftMnemonic = ""
    @State private var draftExplanation = ""
    @State private var confirmDelete = false
    @State private var confirmReset = false
    @State private var addRequest: AddWordRequest?

    private var collectionTerms: Set<String> { Set(allWords.map { $0.term.lowercased() }) }
    private var groupmates: [Word] {
        guard let group = word.meaningGroup else { return [] }
        return allWords.filter { $0.meaningGroup == group && $0.id != word.id }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                meaningCard
                rootsCard
                mnemonicsCard
                if !word.synonyms.isEmpty || !word.antonyms.isEmpty || !groupmates.isEmpty {
                    relatedCard
                }
                memoryCard
                actions
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .pageBackground()
        .navigationTitle("Word")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    word.isFavorite.toggle()
                    save()
                } label: {
                    Image(systemName: word.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(word.isFavorite ? Tone.red.ink : Color.themeInk)
                }
                .accessibilityLabel(word.isFavorite ? "Remove from favourites" : "Add to favourites")
            }
        }
        .sheet(item: $addRequest) { request in
            AddWordView(initialQuery: request.id)
        }
        .alert("Your mnemonic", isPresented: $showMnemonicEditor) {
            TextField("Memory trick", text: $draftMnemonic)
            TextField("Why it works (optional)", text: $draftExplanation)
            Button("Save") { savePersonalMnemonic() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Your own tricks stick best. It will be shown first on the review card.")
        }
        .confirmationDialog("Delete “\(word.term)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                WordActions.delete(word, context: modelContext)
                dismiss()
            }
        }
        .confirmationDialog("Reset progress for “\(word.term)”?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset to new", role: .destructive) {
                word.srsData = SRSData()
                word.tags.removeAll { $0 == "leech" }
                save()
            }
        } message: {
            Text("It will be treated as a new word again.")
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 10) {
            Text(word.term)
                .font(.system(size: 40, weight: .bold, design: .serif))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            HStack(spacing: 10) {
                if let phonetic = word.phoneticSpelling {
                    Text(phonetic)
                        .font(.body)
                        .foregroundStyle(Color.ink2)
                }
                PronounceButton(term: word.term, audioURL: word.pronunciationUrl, fill: .field)
            }
            HStack(spacing: 6) {
                ForEach(word.partOfSpeech.components(separatedBy: ", ").filter { !$0.isEmpty }, id: \.self) {
                    POSBadge(text: $0)
                }
                if let group = word.meaningGroup {
                    TagView(group, tone: .teal, systemImage: "square.stack.3d.up")
                }
            }
            if !word.tags.isEmpty {
                Text(word.tags.map { "#\($0)" }.joined(separator: "  "))
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
            }
        }
        .padding(.top, 12)
    }

    // MARK: Meaning

    private var meaningCard: some View {
        SectionCard("Meaning", systemImage: "text.book.closed", tone: .blue) {
            if let sense = word.keySense, !sense.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow("GRE sense", color: Tone.blue.ink)
                    Text(sense)
                        .font(.serif(.title3))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            let details = (word.detailedMeanings ?? []).filter { !$0.definitions.isEmpty }
            if !details.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow("Dictionary")
                    ForEach(details, id: \.self) { detail in
                        VStack(alignment: .leading, spacing: 6) {
                            if details.count > 1 {
                                Text(detail.partOfSpeech)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Tone.blue.ink)
                            }
                            ForEach(Array(detail.definitions.enumerated()), id: \.offset) { index, definition in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(index + 1)")
                                        .font(.subheadline.monospacedDigit())
                                        .foregroundStyle(Color.ink2)
                                    Text(definition)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            ForEach(Array(detail.examples.prefix(2)), id: \.self) { example in
                                Text("“\(example)”")
                                    .font(.subheadline)
                                    .italic()
                                    .foregroundStyle(Color.ink2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            } else if word.keySense == nil {
                Text(word.meaning)
                ForEach(Array(word.examples.prefix(2)), id: \.self) { example in
                    Text("“\(example)”").font(.subheadline).italic().foregroundStyle(Color.ink2)
                }
            }

            if let sentence = word.contextSentence {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "graduationcap")
                        .foregroundStyle(Tone.blue.ink)
                        .accessibilityLabel("GRE-style sentence")
                    Text(highlightedSentence(sentence, term: word.term))
                        .font(.subheadline)
                        .italic()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.sunken, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
            }

            if let forms = word.forms, !forms.isEmpty {
                Text("Also: \(forms.joined(separator: ", "))")
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
            }
        }
    }

    // MARK: Roots

    private var rootsCard: some View {
        SectionCard("Roots", systemImage: "leaf", tone: .orange) {
            if let origin = (word.roots ?? []).compactMap(\.origin).first(where: { !$0.isEmpty }) {
                Text(origin)
            }
        } content: {
            if (word.roots ?? []).isEmpty && word.etymology == nil {
                Text(word.enrichedAt == nil
                     ? "No roots yet. Find them, along with the GRE sense, a GRE sentence and mnemonics."
                     : "This word has no useful roots (it's borrowed or named after something).")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                if word.enrichedAt == nil {
                    regenerateButton(title: "Find roots and mnemonics")
                }
            } else {
                RootsSection(roots: word.roots ?? [], etymology: word.etymology,
                             family: word.rootFamily ?? [], familyInCollection: collectionTerms,
                             onAdd: { addRequest = AddWordRequest(id: $0) })
            }
        }
    }

    // MARK: Mnemonics

    private var mnemonicsCard: some View {
        let personal = word.personalMnemonics?.filter { !$0.mnemonic.isEmpty } ?? []
        let fetched = word.fetchedMnemonics ?? []
        let shown = word.bestMnemonic?.mnemonic
        return SectionCard("Mnemonics", systemImage: "sparkles", tone: .purple) {
            HStack(spacing: 4) {
                Image(systemName: "star.fill").foregroundStyle(Color.stop)
                Text("shows on the card")
            }
            .font(.footnote)
        } content: {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(personal, id: \.self) { item in
                    mnemonic(MnemonicRow(item: item, isPersonal: true, isPinned: item.mnemonic == shown,
                                         onPin: { pin(item) }),
                             highlighted: item.mnemonic == shown)
                }
                if let legacy = word.mnemonics, !legacy.isEmpty {
                    mnemonic(MnemonicRow(item: MnemonicItem(mnemonic: legacy, explanation: "")),
                             highlighted: legacy == shown)
                }
                ForEach(fetched, id: \.self) { item in
                    mnemonic(MnemonicRow(item: item, isPinned: item.mnemonic == shown, onPin: { pin(item) }),
                             highlighted: item.mnemonic == shown)
                }
                if fetched.isEmpty && personal.isEmpty && (word.mnemonics ?? "").isEmpty {
                    Text("No mnemonics yet.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                }

                if let regenerateError {
                    Text(regenerateError)
                        .font(.footnote)
                        .foregroundStyle(Tone.red.ink)
                }

                HStack(spacing: 8) {
                    regenerateButton(title: word.fetchedMnemonics == nil ? "Generate" : "New ones")
                    Button {
                        draftMnemonic = word.personalMnemonics?.first?.mnemonic ?? ""
                        draftExplanation = word.personalMnemonics?.first?.explanation ?? ""
                        showMnemonicEditor = true
                    } label: {
                        Label("Write my own", systemImage: "pencil")
                    }
                    .buttonStyle(.secondaryAction(.blue, fullWidth: true))
                }
                .padding(.top, 12)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.hairline).frame(height: 1)
                }
            }
        }
    }

    /// The mnemonic shown on the review card sits in a tinted panel.
    @ViewBuilder
    private func mnemonic(_ row: MnemonicRow, highlighted: Bool) -> some View {
        if highlighted {
            row.mnemonicPanel()
        } else {
            row.padding(.horizontal, 12)
        }
    }

    private func regenerateButton(title: String) -> some View {
        Button {
            Task { await regenerate() }
        } label: {
            if isRegenerating {
                HStack(spacing: 6) {
                    ProgressView()
                    Text("Working…")
                }
            } else {
                Label(title, systemImage: "arrow.clockwise")
            }
        }
        .buttonStyle(.secondaryAction(.blue, fullWidth: true))
        .disabled(isRegenerating)
    }

    // MARK: Related

    private var relatedCard: some View {
        SectionCard("Related words", systemImage: "square.stack.3d.up", tone: .teal) {
            if !word.synonyms.isEmpty {
                Eyebrow("Synonyms")
                ChipCloud(items: word.synonyms)
            }
            if !word.antonyms.isEmpty {
                Eyebrow("Opposites")
                ChipCloud(items: word.antonyms)
            }
            if !groupmates.isEmpty, let group = word.meaningGroup {
                Eyebrow("Your “\(group)” words", color: Tone.teal.ink)
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(groupmates) { mate in
                        NavigationLink(value: mate) {
                            WordChip(mate.term, kind: .group)
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
        }
    }

    // MARK: Memory

    private var memoryCard: some View {
        let status = word.srsData.cardStatus
        let recall = SRSEngine.retrievability(of: word.srsData)
        return SectionCard("Memory", systemImage: "waveform.path.ecg") {
            StatusTag(status: status)
        } content: {
            if word.srsData.isNew {
                Text("Not studied yet. It will appear among today's new words.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
            } else {
                StatStrip(items: memoryStats(recall: recall), centered: false)
                Group {
                    if let due = word.srsData.nextReviewDate {
                        Text("Next review \(due, format: .relative(presentation: .named)). Reviewed \(word.srsData.reps ?? 0)×, forgotten \(word.lapses)× after learning.")
                    } else {
                        Text("Reviewed \(word.srsData.reps ?? 0)×, forgotten \(word.lapses)× after learning.")
                    }
                }
                .font(.footnote)
                .foregroundStyle(Color.ink2)
            }
        }
    }

    private func memoryStats(recall: Double?) -> [StatItem] {
        var items: [StatItem] = []
        if let recall {
            items.append(StatItem(value: "\(Int((recall * 100).rounded()))%", label: "recall now",
                                  color: recall < 0.8 ? Tone.orange.ink : Tone.green.ink))
        }
        if let s = word.srsData.stability {
            let strength = s < 1 ? "<1 day" : (Int(s.rounded()) == 1 ? "1 day" : "\(Int(s.rounded())) days")
            items.append(StatItem(value: strength, label: "memory strength"))
        }
        if let d = word.srsData.difficulty {
            items.append(StatItem(value: String(format: "%.1f", d), label: "difficulty of 10",
                                  color: d >= 7 ? Tone.red.ink : Color.primary))
        }
        return items
    }

    private var actions: some View {
        HStack {
            Button { confirmReset = true } label: {
                Label("Reset progress", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(.quietAction(Color.ink2))
            Spacer()
            Button { confirmDelete = true } label: {
                Label("Delete word", systemImage: "trash")
            }
            .buttonStyle(.quietAction(Tone.red.ink))
        }
        .padding(.horizontal, 4)
    }

    // MARK: Logic

    private func pin(_ item: MnemonicItem) {
        word.preferredMnemonic = word.preferredMnemonic == item.mnemonic ? nil : item.mnemonic
        save()
    }

    private func savePersonalMnemonic() {
        let text = draftMnemonic.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            word.personalMnemonics = nil
        } else {
            word.personalMnemonics = [MnemonicItem(mnemonic: text, explanation: draftExplanation)]
            word.preferredMnemonic = text
        }
        save()
    }

    private func regenerate() async {
        isRegenerating = true
        regenerateError = nil
        do {
            try await WordEnrichmentService.shared.enrich(word: word, avoidCurrent: word.fetchedMnemonics != nil)
            save()
        } catch {
            regenerateError = error.localizedDescription
        }
        isRegenerating = false
    }

    private func save() {
        word.touch()
        try? modelContext.save()
        WidgetPublisher.publish(context: modelContext)
        Task { await FirebaseService.shared.syncChanged(context: modelContext) }
    }
}
