import SwiftUI
import SwiftData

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
                VStack(spacing: 22) {
                    searchField

                    if let error = viewModel.errorMessage {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(error)
                                .foregroundColor(.red)
                                .font(.callout)
                            if !viewModel.suggestions.isEmpty {
                                FlowLayout {
                                    ForEach(viewModel.suggestions, id: \.self) { suggestion in
                                        Button {
                                            Task { await viewModel.useSuggestion(suggestion) }
                                        } label: {
                                            Chip(text: suggestion, systemImage: "arrow.turn.down.right")
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 4)
                    }

                    if !viewModel.searchResults.isEmpty {
                        if let existing = alreadySaved {
                            Label("“\(existing.term)” is already in your collection (\(existing.srsData.cardStatus.displayName.lowercased())).",
                                  systemImage: "checkmark.circle.fill")
                                .font(.callout)
                                .foregroundStyle(.green)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        definitionsSection
                        enrichmentSection
                        personalSection

                        Button(action: {
                            viewModel.saveWord(context: modelContext)
                            dismiss()
                        }) {
                            Text(alreadySaved == nil ? "Save Word" : "Already Saved")
                                .font(.headline)
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(alreadySaved == nil ? Color.theme : Color.gray.opacity(0.4))
                                .cornerRadius(12)
                        }
                        .disabled(alreadySaved != nil)
                        .padding(.top, 4)
                    }
                }
                .padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Add New Word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .overlay(alignment: .top) { toast }
            .onChange(of: viewModel.rateLimitMessage) { _, newValue in
                if let msg = newValue {
                    toastMessage = msg
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { showToast = true }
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
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)

            TextField("Enter an English word...", text: $viewModel.searchQuery)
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
        .padding()
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    private var definitionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Definitions")
                    .font(.headline)
                    .foregroundColor(.secondary)
                Spacer()
                if let source = viewModel.lookup?.source {
                    Text(source)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 4)

            ForEach(viewModel.searchResults, id: \.id) { result in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(result.word.capitalized)
                                .font(.title2.bold())
                            if let phonetic = result.phonetic {
                                Text(phonetic)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        POSBadge(text: result.partOfSpeech)
                        if viewModel.searchResults.count > 1 {
                            Button(action: {
                                withAnimation {
                                    if let idx = viewModel.searchResults.firstIndex(where: { $0.id == result.id }) {
                                        viewModel.searchResults.remove(at: idx)
                                    }
                                }
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title3)
                                    .foregroundColor(Color.secondary.opacity(0.5))
                                    .padding(.leading, 4)
                            }
                            .accessibilityLabel("Remove this sense")
                        }
                    }

                    ForEach(result.shortDefinitions, id: \.self) { def in
                        Text("• \(def)")
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    let uniqueForms = result.stems.filter { $0.lowercased() != result.word.lowercased() }
                    if !uniqueForms.isEmpty {
                        Text("Forms: \(uniqueForms.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if let example = result.examples.first {
                        Text("“\(example)”")
                            .font(.subheadline)
                            .italic()
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .cornerRadius(14)
            }
        }
    }

    @ViewBuilder
    private var enrichmentSection: some View {
        if viewModel.isEnriching {
            HStack(spacing: 10) {
                ProgressView()
                Text("Finding roots and writing mnemonics…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .cornerRadius(14)
        } else if let note = viewModel.enrichmentNote {
            Label(note, systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        if let e = viewModel.enrichment {
            if let sense = e.keySense {
                SectionCard("GRE sense", systemImage: "target", tint: .theme) {
                    Text(sense).font(.body.weight(.medium))
                    if let group = e.meaningGroup {
                        Chip(text: "meaning group: \(group)", color: .teal, systemImage: "square.stack.3d.up")
                    }
                    if let sentence = e.sentence {
                        Text(sentence)
                            .font(.subheadline)
                            .italic()
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !(e.roots ?? []).isEmpty || e.etymology != nil {
                SectionCard("Root words", systemImage: "leaf", tint: .orange) {
                    RootsSection(roots: e.roots ?? [], etymology: e.etymology ?? viewModel.lookup?.etymology,
                                 family: e.rootFamily ?? [], familyInCollection: collectionTerms)
                }
            }

            if !viewModel.fetchedMnemonics.isEmpty {
                SectionCard("Mnemonics · tap ★ to show on the card", systemImage: "sparkles", tint: .purple) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(viewModel.fetchedMnemonics, id: \.self) { item in
                            MnemonicRow(item: item,
                                        isPinned: viewModel.pinnedMnemonic == item.mnemonic,
                                        onPin: { viewModel.togglePin(item) })
                        }
                        Button {
                            Task { await viewModel.regenerate() }
                        } label: {
                            Label("Try different mnemonics", systemImage: "arrow.clockwise")
                                .font(.subheadline)
                        }
                        .disabled(viewModel.isEnriching)
                    }
                }
            }

            let syns = orderedUnique(viewModel.searchResults.flatMap { $0.synonyms } + (e.synonyms ?? []))
            if !syns.isEmpty {
                SectionCard("Synonyms", systemImage: "equal.circle", tint: .green) {
                    ChipCloud(items: Array(syns.prefix(8)), color: .green)
                }
            }
        }
    }

    private var personalSection: some View {
        SectionCard("Personal study context", systemImage: "person", tint: .secondary) {
            TextField("Add tags (e.g., GRE, Week1)", text: $viewModel.tags)
                .padding(12)
                .background(Color(uiColor: .tertiarySystemGroupedBackground))
                .cornerRadius(10)
            TextField("Your own memory trick (optional)", text: $viewModel.mnemonicText, axis: .vertical)
                .padding(12)
                .background(Color(uiColor: .tertiarySystemGroupedBackground))
                .cornerRadius(10)
            if !viewModel.mnemonicText.isEmpty {
                TextField("Why it works", text: $viewModel.mnemonicDescription, axis: .vertical)
                    .padding(12)
                    .background(Color(uiColor: .tertiarySystemGroupedBackground))
                    .cornerRadius(10)
            }
        }
    }

    @ViewBuilder
    private var toast: some View {
        if showToast {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.orange.opacity(0.2))
                        .frame(width: 36, height: 36)
                    Image(systemName: "clock.badge.exclamationmark.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(
                            LinearGradient(colors: [Color.orange, Color.yellow],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Rate Limit Reached")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Text(toastMessage
                        .replacingOccurrences(of: "⏳ ", with: "")
                        .replacingOccurrences(of: "AI mnemonics unavailable — ", with: ""))
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(white: 0.1).opacity(0.95))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(Color.orange.opacity(0.3), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .zIndex(1)
        }
    }
}
