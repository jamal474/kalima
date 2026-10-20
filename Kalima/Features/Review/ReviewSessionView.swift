import SwiftUI
import SwiftData

struct ReviewSessionView: View {
    enum Mode {
        /// Today's due cards + new words (changes the schedule).
        case scheduled(extraNew: Int)
        /// Flip through a list without touching the schedule.
        case practice([Word])
    }

    let mode: Mode

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = ReviewSessionViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.sessionCompleted {
                    SessionSummaryView(viewModel: viewModel, onDone: { dismiss() })
                } else if let card = viewModel.currentCard {
                    FlashcardView(
                        card: card,
                        kind: viewModel.currentKind,
                        isShowingAnswer: viewModel.isShowingAnswer,
                        intervalLabels: viewModel.intervalLabels,
                        isPractice: viewModel.isPractice,
                        groupmates: viewModel.groupmates(of: card),
                        onReveal: { withAnimation(.snappy) { viewModel.revealAnswer() } },
                        onRate: { rating in viewModel.submitRating(rating, context: modelContext) }
                    )
                    .id(card.id)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .opacity))
                } else {
                    ProgressView("Loading cards...")
                }
            }
            .animation(.snappy, value: viewModel.currentCard?.id)
            .safeAreaInset(edge: .top) {
                if viewModel.hasStarted && !viewModel.sessionCompleted {
                    SessionProgressHeader(viewModel: viewModel)
                }
            }
            .navigationTitle(viewModel.isPractice ? "Practice" : "Review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if viewModel.canUndo {
                        Button {
                            withAnimation(.snappy) { viewModel.undoLastRating(context: modelContext) }
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                        }
                        .accessibilityLabel("Undo last rating")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .font(.title3.bold())
                            .foregroundColor(.theme)
                    }
                    .accessibilityLabel("Close")
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: viewModel.reviewedCount)
            .onAppear {
                guard !viewModel.hasStarted else { return }
                switch mode {
                case .scheduled(let extra): viewModel.start(context: modelContext, extraNew: extra)
                case .practice(let words): viewModel.startPractice(words: words, context: modelContext)
                }
            }
        }
    }
}

// MARK: - Progress header

struct SessionProgressHeader: View {
    let viewModel: ReviewSessionViewModel

    var body: some View {
        VStack(spacing: 6) {
            ProgressView(value: viewModel.progress)
                .tint(.theme)
            HStack(spacing: 14) {
                if !viewModel.isPractice {
                    countLabel(viewModel.remainingNew, "new", .theme)
                    countLabel(viewModel.remainingLearning, "learning", .orange)
                }
                countLabel(viewModel.remainingReview, viewModel.isPractice ? "left" : "review", .green)
                Spacer()
                Text("\(viewModel.reviewedCount) done")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func countLabel(_ value: Int, _ title: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Text("\(value)").font(.caption.bold().monospacedDigit()).foregroundStyle(color)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Card

struct FlashcardView: View {
    let card: Word
    let kind: ReviewSessionViewModel.QueueKind
    let isShowingAnswer: Bool
    let intervalLabels: [ReviewRating: String]
    let isPractice: Bool
    let groupmates: [String]
    let onReveal: () -> Void
    let onRate: (ReviewRating) -> Void

    @ObservedObject private var pronunciation = PronunciationService.shared
    @State private var showRootHint = false
    @State private var showSentenceHint = false
    @State private var showMoreMnemonics = false

    var body: some View {
        VStack(spacing: 0) {
            front
                .padding(.top, 24)
                .padding(.horizontal)

            if isShowingAnswer {
                ScrollView {
                    answer
                        .padding(.horizontal)
                        .padding(.vertical, 12)
                }
                ratingBar
            } else {
                Spacer()
                hints
                    .padding(.horizontal)
                Button(action: onReveal) {
                    Text("Show Answer")
                        .font(.headline)
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.theme)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(.horizontal)
                .padding(.bottom, 30)
                .padding(.top, 12)
            }
        }
    }

    // MARK: Front

    private var front: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                kindBadge
                if card.lapses > 0 {
                    Text("forgot \(card.lapses)×")
                        .font(.caption2.bold())
                        .foregroundStyle(.red)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.red.opacity(0.1))
                        .clipShape(Capsule())
                }
                if card.tags.contains("leech") {
                    Label("leech", systemImage: "ant.fill")
                        .font(.caption2.bold())
                        .foregroundStyle(.brown)
                }
            }

            Text(card.term)
                .font(.system(size: 44, weight: .bold, design: .serif))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .lineLimit(2)

            HStack(spacing: 10) {
                if let phonetic = card.phoneticSpelling {
                    Text(phonetic)
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
                Button(action: {
                    if pronunciation.isPlaying {
                        pronunciation.stopAll()
                    } else {
                        pronunciation.speak(word: card.term, audioURL: card.pronunciationUrl)
                    }
                }) {
                    Image(systemName: pronunciation.isPlaying ? "stop.circle.fill" : "speaker.wave.2.fill")
                        .font(.title3)
                        .foregroundColor(.theme)
                }
                .accessibilityLabel("Pronounce")
            }
        }
    }

    private var kindBadge: some View {
        let (title, color): (String, Color) = {
            if isPractice { return ("PRACTICE", .purple) }
            switch kind {
            case .new:      return ("NEW", .theme)
            case .learning: return ("LEARNING", .orange)
            case .review:   return ("REVIEW", .green)
            }
        }()
        return Text(title)
            .font(.caption2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    // MARK: Hints (before reveal)

    @ViewBuilder
    private var hints: some View {
        VStack(spacing: 10) {
            if showSentenceHint, let sentence = card.contextSentence {
                Text(highlighted(sentence, term: card.term))
                    .font(.callout)
                    .italic()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            if showRootHint, let roots = card.roots, !roots.isEmpty {
                RootBreakdownView(roots: roots, compact: true)
                    .transition(.opacity)
            }
            HStack(spacing: 10) {
                if card.contextSentence != nil && !showSentenceHint {
                    Button { withAnimation { showSentenceHint = true } } label: {
                        Label("Sentence hint", systemImage: "text.quote")
                    }
                }
                if !(card.roots ?? []).isEmpty && !showRootHint {
                    Button { withAnimation { showRootHint = true } } label: {
                        Label("Root hint", systemImage: "leaf")
                    }
                }
            }
            .font(.subheadline)
            .buttonStyle(.bordered)
            .tint(.secondary)
        }
    }

    // MARK: Answer

    private var answer: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Meaning
            VStack(alignment: .leading, spacing: 8) {
                if let sense = card.keySense, !sense.isEmpty {
                    Text(sense)
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let details = card.detailedMeanings, !details.isEmpty {
                    ForEach(details, id: \.self) { detail in
                        if let def = detail.definitions.first {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                POSBadge(text: detail.partOfSpeech)
                                Text(def)
                                    .font(card.keySense == nil ? Font.title3 : Font.subheadline)
                                    .foregroundStyle(card.keySense == nil ? Color.primary : Color.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        POSBadge(text: card.partOfSpeech)
                        Text(card.meaning).font(.title3)
                    }
                }
                if let sentence = card.contextSentence ?? card.examples.first {
                    Text(highlighted(sentence, term: card.term))
                        .font(.subheadline)
                        .italic()
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Roots
            if let roots = card.roots, !roots.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    RootBreakdownView(roots: roots, compact: true)
                    if let etymology = card.etymology {
                        Text(etymology)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            // Best mnemonic (more prominent once you've forgotten it)
            if let best = card.bestMnemonic {
                VStack(alignment: .leading, spacing: 8) {
                    MnemonicRow(item: best)
                    let others = allMnemonics.filter { $0.mnemonic != best.mnemonic }
                    if !others.isEmpty {
                        DisclosureGroup(isExpanded: $showMoreMnemonics) {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(others, id: \.self) { MnemonicRow(item: $0) }
                            }
                            .padding(.top, 6)
                        } label: {
                            Text("\(others.count) more").font(.caption.bold())
                        }
                        .tint(.purple)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.purple.opacity(card.lapses > 0 ? 0.14 : 0.07))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            // Synonyms + meaning group (Sentence Equivalence practice)
            if !card.synonyms.isEmpty || !groupmates.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    if !card.synonyms.isEmpty {
                        Text("Synonyms").font(.caption.bold()).foregroundStyle(.green)
                        ChipCloud(items: Array(card.synonyms.prefix(5)), color: .green)
                    }
                    if let group = card.meaningGroup, !groupmates.isEmpty {
                        Text("Your “\(group)” words").font(.caption.bold()).foregroundStyle(.teal)
                        ChipCloud(items: Array(groupmates.prefix(6)), color: .teal)
                    }
                }
            }
        }
    }

    private var allMnemonics: [MnemonicItem] {
        var items = card.personalMnemonics?.filter { !$0.mnemonic.isEmpty } ?? []
        if let legacy = card.mnemonics, !legacy.isEmpty { items.append(MnemonicItem(mnemonic: legacy, explanation: "")) }
        items += card.fetchedMnemonics ?? []
        return items
    }

    // MARK: Rating

    private var ratingBar: some View {
        HStack(spacing: 10) {
            if isPractice {
                RatingButton(title: "Missed", subtitle: nil, color: .red) { onRate(.again) }
                RatingButton(title: "Got it", subtitle: nil, color: .green) { onRate(.good) }
            } else {
                RatingButton(title: "Again", subtitle: intervalLabels[.again], color: .red) { onRate(.again) }
                RatingButton(title: "Hard", subtitle: intervalLabels[.hard], color: .orange) { onRate(.hard) }
                RatingButton(title: "Good", subtitle: intervalLabels[.good], color: .green) { onRate(.good) }
                RatingButton(title: "Easy", subtitle: intervalLabels[.easy], color: .theme) { onRate(.easy) }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 14)
        .background(Color(uiColor: .systemBackground))
    }

    /// Bolds the word (or its inflected form) inside an example sentence.
    private func highlighted(_ sentence: String, term: String) -> AttributedString {
        var text = AttributedString(sentence)
        let stem = String(term.prefix(max(4, term.count - 2)))
        guard let match = sentence.range(of: stem, options: .caseInsensitive) else { return text }
        var end = match.upperBound
        while end < sentence.endIndex, sentence[end].isLetter {
            end = sentence.index(after: end)
        }
        let found = String(sentence[match.lowerBound..<end])
        if let range = text.range(of: found) {
            var emphasis = AttributeContainer()
            emphasis.font = Font.subheadline.bold().italic()
            emphasis.foregroundColor = Color.primary
            text[range].mergeAttributes(emphasis)
        }
        return text
    }
}

struct RatingButton: View {
    let title: String
    let subtitle: String?
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2.monospacedDigit())
                        .opacity(0.85)
                }
            }
            .foregroundColor(color == .theme ? .black : .white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, subtitle == nil ? 14 : 9)
            .background(
                LinearGradient(gradient: Gradient(colors: [color.opacity(0.75), color]), startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: color.opacity(0.35), radius: 4, x: 0, y: 2)
        }
    }
}
