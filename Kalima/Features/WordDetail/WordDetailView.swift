import SwiftUI
import SwiftData

struct WordDetailView: View {
    let word: Word

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allWords: [Word]
    @ObservedObject private var pronunciation = PronunciationService.shared

    @State private var isRegenerating = false
    @State private var regenerateError: String?
    @State private var showMnemonicEditor = false
    @State private var draftMnemonic = ""
    @State private var draftExplanation = ""
    @State private var confirmDelete = false
    @State private var confirmReset = false

    private var collectionTerms: Set<String> { Set(allWords.map { $0.term.lowercased() }) }
    private var groupmates: [Word] {
        guard let group = word.meaningGroup else { return [] }
        return allWords.filter { $0.meaningGroup == group && $0.id != word.id }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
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
            .padding(.horizontal)
            .padding(.bottom, 40)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Word Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    word.isFavorite.toggle()
                    save()
                } label: {
                    Image(systemName: word.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(word.isFavorite ? Color.pink : Color.theme)
                }
                .accessibilityLabel(word.isFavorite ? "Remove from favourites" : "Add to favourites")
            }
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
        VStack(spacing: 8) {
            Text(word.term)
                .font(.system(size: 44, weight: .bold, design: .serif))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            HStack(spacing: 10) {
                if let phonetic = word.phoneticSpelling {
                    Text(phonetic)
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
                Button(action: {
                    if pronunciation.isPlaying {
                        pronunciation.stopAll()
                    } else {
                        pronunciation.speak(word: word.term, audioURL: word.pronunciationUrl)
                    }
                }) {
                    Image(systemName: pronunciation.isPlaying ? "stop.circle.fill" : "speaker.wave.2.fill")
                        .font(.title3)
                        .foregroundColor(.theme)
                }
                .accessibilityLabel("Pronounce")
            }
            HStack(spacing: 6) {
                ForEach(word.partOfSpeech.components(separatedBy: ", "), id: \.self) { POSBadge(text: $0) }
                if let group = word.meaningGroup {
                    Chip(text: group, color: .teal, systemImage: "square.stack.3d.up")
                }
            }
            if !word.tags.isEmpty {
                Text(word.tags.map { "#\($0)" }.joined(separator: "  "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 16)
    }

    // MARK: Meaning

    private var meaningCard: some View {
        SectionCard("Meaning", systemImage: "text.book.closed", tint: .theme) {
            if let sense = word.keySense {
                Text(sense)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let details = word.detailedMeanings, !details.isEmpty {
                ForEach(details, id: \.self) { detail in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(detail.partOfSpeech.capitalized)
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        ForEach(detail.definitions, id: \.self) { def in
                            Text("• \(def)")
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(Array(detail.examples.prefix(2)), id: \.self) { example in
                            Text("“\(example)”")
                                .font(.subheadline)
                                .italic()
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else {
                Text(word.meaning).font(.body)
                ForEach(Array(word.examples.prefix(2)), id: \.self) { example in
                    Text("“\(example)”").font(.subheadline).italic().foregroundStyle(.secondary)
                }
            }
            if let sentence = word.contextSentence {
                Divider()
                Label {
                    Text(sentence)
                        .font(.subheadline)
                        .italic()
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "graduationcap").foregroundStyle(Color.theme)
                }
            }
            if let forms = word.forms, !forms.isEmpty {
                Text("Forms: \(forms.joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Roots

    private var rootsCard: some View {
        SectionCard("Root words", systemImage: "leaf", tint: .orange) {
            if (word.roots ?? []).isEmpty && word.etymology == nil {
                Text(word.enrichedAt == nil
                     ? "No roots yet. Tap below to find the roots, a GRE sentence and better mnemonics."
                     : "This word has no useful roots (it's borrowed or named after something).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if word.enrichedAt == nil { regenerateButton(title: "Find roots & mnemonics") }
            } else {
                RootsSection(roots: word.roots ?? [], etymology: word.etymology,
                             family: word.rootFamily ?? [], familyInCollection: collectionTerms)
            }
        }
    }

    // MARK: Mnemonics

    private var mnemonicsCard: some View {
        SectionCard("Mnemonics · ★ = shown on the card", systemImage: "sparkles", tint: .purple) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(word.personalMnemonics?.filter { !$0.mnemonic.isEmpty } ?? [], id: \.self) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("YOURS").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.theme)
                        MnemonicRow(item: item, isPinned: isPinned(item), onPin: { pin(item) })
                    }
                }
                if let legacy = word.mnemonics, !legacy.isEmpty {
                    MnemonicRow(item: MnemonicItem(mnemonic: legacy, explanation: ""))
                }
                ForEach(word.fetchedMnemonics ?? [], id: \.self) { item in
                    MnemonicRow(item: item, isPinned: isPinned(item), onPin: { pin(item) })
                }
                if (word.fetchedMnemonics ?? []).isEmpty && (word.personalMnemonics ?? []).isEmpty {
                    Text("No mnemonics yet.").font(.subheadline).foregroundStyle(.secondary)
                }

                if let regenerateError {
                    Text(regenerateError).font(.caption).foregroundStyle(.red)
                }

                HStack {
                    regenerateButton(title: word.fetchedMnemonics == nil ? "Generate" : "Try different ones")
                    Spacer()
                    Button {
                        draftMnemonic = word.personalMnemonics?.first?.mnemonic ?? ""
                        draftExplanation = word.personalMnemonics?.first?.explanation ?? ""
                        showMnemonicEditor = true
                    } label: {
                        Label("Write my own", systemImage: "pencil")
                    }
                }
                .font(.subheadline)
            }
        }
    }

    private func regenerateButton(title: String) -> some View {
        Button {
            Task { await regenerate() }
        } label: {
            if isRegenerating {
                HStack(spacing: 6) { ProgressView(); Text("Working…") }
            } else {
                Label(title, systemImage: "arrow.clockwise")
            }
        }
        .disabled(isRegenerating)
    }

    // MARK: Related

    private var relatedCard: some View {
        SectionCard("Related words", systemImage: "equal.circle", tint: .green) {
            if !word.synonyms.isEmpty {
                Text("Synonyms").font(.caption.bold()).foregroundStyle(.secondary)
                ChipCloud(items: word.synonyms, color: .green)
            }
            if !word.antonyms.isEmpty {
                Text("Antonyms").font(.caption.bold()).foregroundStyle(.secondary)
                ChipCloud(items: word.antonyms, color: .red)
            }
            if !groupmates.isEmpty, let group = word.meaningGroup {
                Text("Your other “\(group)” words").font(.caption.bold()).foregroundStyle(.secondary)
                FlowLayout {
                    ForEach(groupmates) { mate in
                        NavigationLink(value: mate) {
                            Chip(text: mate.term, color: .teal)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Memory

    private var memoryCard: some View {
        let status = word.srsData.cardStatus
        let recall = SRSEngine.retrievability(of: word.srsData)
        return SectionCard("Memory", systemImage: "brain.head.profile", tint: .secondary) {
            HStack {
                Text(status.displayName.uppercased())
                    .font(.caption.bold())
                    .foregroundColor(status.color)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(status.color.opacity(0.15))
                    .clipShape(Capsule())
                Spacer()
                if !word.srsData.isNew, let due = word.srsData.nextReviewDate {
                    Text("Next: \(due, format: .relative(presentation: .named))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if word.srsData.isNew {
                Text("Not studied yet — it will appear among today's new words.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                HStack {
                    if let recall {
                        Metric(value: "\(Int((recall * 100).rounded()))%", label: "recall now",
                               systemImage: "waveform.path.ecg", color: recall < 0.8 ? .orange : .green)
                    }
                    if let s = word.srsData.stability {
                        Metric(value: s < 1 ? "<1 d" : "\(Int(s.rounded())) d", label: "memory strength",
                               systemImage: "dumbbell.fill", color: .theme)
                    }
                    if let d = word.srsData.difficulty {
                        Metric(value: String(format: "%.1f", d), label: "difficulty /10",
                               systemImage: "gauge.with.dots.needle.50percent", color: d >= 7 ? .red : .secondary)
                    }
                }
                Text("Reviewed \(word.srsData.reps ?? 0)× · forgotten \(word.lapses)× after learning")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var actions: some View {
        HStack {
            Button(role: .destructive) { confirmReset = true } label: {
                Label("Reset progress", systemImage: "arrow.counterclockwise")
            }
            Spacer()
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    // MARK: Logic

    private func isPinned(_ item: MnemonicItem) -> Bool {
        word.preferredMnemonic == item.mnemonic
    }

    private func pin(_ item: MnemonicItem) {
        word.preferredMnemonic = isPinned(item) ? nil : item.mnemonic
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
