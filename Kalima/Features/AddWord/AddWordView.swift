import SwiftUI
import SwiftData

/// Opens the add sheet pre-filled with a word (root families, Explore).
struct AddWordRequest: Identifiable {
    let id: String
}

struct AddWordView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var existingWords: [Word]
    @State private var viewModel = AddWordViewModel()
    @State private var showToast = false
    @State private var toastMessage = ""
    @State private var toastTask: Task<Void, Never>? = nil
    @FocusState private var searchFocused: Bool

    /// Pre-fills the search (e.g. tapping a root-family word).
    var initialQuery: String = ""

    private var alreadySaved: Word? {
        guard let term = viewModel.searchResults.first?.word.lowercased() else { return nil }
        return existingWords.first { $0.term.lowercased() == term }
    }

    private var collectionTerms: Set<String> {
        Set(existingWords.map { $0.term.lowercased() })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    searchField

                    if let error = viewModel.errorMessage {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(error)
                                .font(.callout)
                                .foregroundStyle(Tone.red.ink)
                            if !viewModel.suggestions.isEmpty {
                                Eyebrow("Did you mean")
                                FlowLayout(spacing: 8, lineSpacing: 8) {
                                    ForEach(viewModel.suggestions, id: \.self) { suggestion in
                                        Button {
                                            Task { await viewModel.useSuggestion(suggestion) }
                                        } label: {
                                            WordChip(suggestion)
                                        }
                                        .buttonStyle(.pressable)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                    }

                    if !viewModel.searchResults.isEmpty {
                        if let existing = alreadySaved {
                            Label("“\(existing.term)” is already in your list (\(existing.srsData.cardStatus.displayName.lowercased())).",
                                  systemImage: "checkmark.circle.fill")
                                .font(.callout)
                                .foregroundStyle(Tone.green.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        definitionsSection
                        enrichmentSection
                        personalSection

                        VStack(spacing: 8) {
                            Button(alreadySaved == nil ? "Save word" : "Already in your list") {
                                viewModel.saveWord(context: modelContext)
                                dismiss()
                            }
                            .buttonStyle(.primaryAction)
                            .disabled(alreadySaved != nil)
                            if viewModel.isEnriching && alreadySaved == nil {
                                Text("You can save now. Roots and mnemonics will finish in the background.")
                                    .font(.footnote)
                                    .foregroundStyle(Color.ink2)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .pageBackground()
            .navigationTitle("Add a word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .tint(Color.themeInk)
                }
            }
            .overlay(alignment: .top) { toast }
            .onChange(of: viewModel.rateLimitMessage) { _, newValue in
                if let msg = newValue {
                    toastMessage = msg
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { showToast = true }
                    toastTask?.cancel()
                    toastTask = Task {
                        try? await Task.sleep(for: .seconds(5))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeOut(duration: 0.35)) { showToast = false }
                    }
                } else {
                    toastTask?.cancel()
                    withAnimation(.easeOut(duration: 0.25)) { showToast = false }
                }
            }
            .task {
                if !initialQuery.isEmpty && viewModel.searchQuery.isEmpty {
                    viewModel.searchQuery = initialQuery
                    await viewModel.searchWord()
                } else if initialQuery.isEmpty {
                    searchFocused = true
                }
            }
        }
    }

    // MARK: - Sections

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.ink2)

            TextField("Type a word", text: $viewModel.searchQuery)
                .font(.body)
                .focused($searchFocused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit {
                    Task { await viewModel.searchWord() }
                }
                .submitLabel(.search)

            if viewModel.isSearching {
                ProgressView()
                    .padding(.leading, 4)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(Color.card, in: shape)
        .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
    }

    private var definitionsSection: some View {
        VStack(spacing: 12) {
            ForEach(viewModel.searchResults, id: \.id) { result in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.word.lowercased())
                                .font(.system(size: 30, weight: .bold, design: .serif))
                            if let phonetic = result.phonetic {
                                Text(phonetic)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.ink2)
                            }
                        }
                        Spacer(minLength: 0)
                        POSBadge(text: result.partOfSpeech)
                        if viewModel.searchResults.count > 1 {
                            Button {
                                withAnimation {
                                    if let idx = viewModel.searchResults.firstIndex(where: { $0.id == result.id }) {
                                        viewModel.searchResults.remove(at: idx)
                                    }
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(Color.ink2.opacity(0.6))
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.pressable)
                            .accessibilityLabel("Remove this sense")
                        }
                    }

                    ForEach(Array(result.shortDefinitions.enumerated()), id: \.offset) { index, definition in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(index + 1)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Color.ink2)
                            Text(definition)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if let example = result.examples.first {
                        Text("“\(example)”")
                            .font(.subheadline)
                            .italic()
                            .foregroundStyle(Color.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    let uniqueForms = result.stems.filter { $0.lowercased() != result.word.lowercased() }
                    HStack(alignment: .firstTextBaseline) {
                        if !uniqueForms.isEmpty {
                            Text("Also: \(uniqueForms.joined(separator: ", "))")
                        }
                        Spacer(minLength: 8)
                        if let source = viewModel.lookup?.source {
                            Text(source)
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                }
                .cardSurface()
            }
        }
    }

    @ViewBuilder
    private var enrichmentSection: some View {
        if viewModel.isEnriching {
            HStack(spacing: 10) {
                ProgressView()
                Text("Finding the GRE sense, roots and mnemonics…")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
            }
            .cardSurface()
        } else if let note = viewModel.enrichmentNote {
            Label(note, systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(Color.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        if let e = viewModel.enrichment {
            if let sense = e.keySense {
                SectionCard("GRE sense", systemImage: "scope", tone: .blue) {
                    if let group = e.meaningGroup {
                        TagView(group, tone: .teal, systemImage: "square.stack.3d.up")
                    }
                } content: {
                    Text(sense)
                        .font(.serif(.title3))
                        .fixedSize(horizontal: false, vertical: true)
                    if let sentence = e.sentence, let term = viewModel.searchResults.first?.word {
                        Text(highlightedSentence(sentence, term: term))
                            .font(.subheadline)
                            .italic()
                            .foregroundStyle(Color.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Saved with the word. It leads the answer on the review card.")
                        .font(.caption)
                        .foregroundStyle(Color.ink2)
                }
            }

            if !(e.roots ?? []).isEmpty || e.etymology != nil {
                SectionCard("Roots", systemImage: "leaf", tone: .orange) {
                    if let origin = (e.roots ?? []).compactMap(\.origin).first(where: { !$0.isEmpty }) {
                        Text(origin)
                    }
                } content: {
                    RootsSection(roots: e.roots ?? [], etymology: e.etymology ?? viewModel.lookup?.etymology,
                                 family: e.rootFamily ?? [], familyInCollection: collectionTerms)
                }
            }

            if !viewModel.fetchedMnemonics.isEmpty {
                SectionCard("Mnemonics", systemImage: "sparkles", tone: .purple) {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill").foregroundStyle(Color.stop)
                        Text("shows on the card")
                    }
                    .font(.footnote)
                } content: {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(viewModel.fetchedMnemonics.enumerated()), id: \.element) { index, item in
                            // The pinned one, or the first if none is pinned, is what the card shows.
                            let shown = viewModel.pinnedMnemonic == item.mnemonic
                                || (viewModel.pinnedMnemonic == nil && index == 0)
                            let row = MnemonicRow(item: item,
                                                  isPinned: viewModel.pinnedMnemonic == item.mnemonic,
                                                  onPin: { viewModel.togglePin(item) })
                            if shown {
                                row.mnemonicPanel()
                            } else {
                                row.padding(.horizontal, 12)
                            }
                        }
                        Button {
                            Task { await viewModel.regenerate() }
                        } label: {
                            Label("New ones", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.secondaryAction)
                        .disabled(viewModel.isEnriching)
                    }
                }
            }

            let syns = orderedUnique(viewModel.searchResults.flatMap { $0.synonyms } + (e.synonyms ?? []))
            if !syns.isEmpty {
                SectionCard("Synonyms", systemImage: "equal", tone: .green) {
                    ChipCloud(items: Array(syns.prefix(8)))
                }
            }
        }
    }

    private var personalSection: some View {
        SectionCard("Your notes", systemImage: "square.and.pencil") {
            noteField("Tags", placeholder: "GRE, week 3", text: $viewModel.tags)
            noteField("Your own memory trick", placeholder: "Optional", text: $viewModel.mnemonicText)
            if !viewModel.mnemonicText.isEmpty {
                noteField("Why it works", placeholder: "Optional", text: $viewModel.mnemonicDescription)
            }
        }
    }

    private func noteField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(Color.ink2)
            TextField(placeholder, text: text, axis: .vertical)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(Color.sunken, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
        }
    }

    @ViewBuilder
    private var toast: some View {
        if showToast {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tone.orange.ink)
                    .frame(width: 32, height: 32)
                    .background(Tone.orange.fill, in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Free AI limit reached")
                        .font(.subheadline.weight(.semibold))
                    Text(toastMessage)
                        .font(.footnote)
                        .foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.block, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.12), radius: 12, y: 6)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .zIndex(1)
        }
    }
}
