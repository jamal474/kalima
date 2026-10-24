import SwiftUI
import SwiftData

struct ReviewSessionView: View {
    enum Mode {
        /// Today's due words + new words (changes the schedule).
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
                    ProgressView("Loading…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .pageBackground()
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
                        .tint(Color.themeInk)
                        .accessibilityLabel("Undo last rating")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                    }
                    .tint(Color.themeInk)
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
        VStack(spacing: 8) {
            ProgressView(value: viewModel.progress)
                .tint(Color.theme)
            HStack(spacing: 14) {
                if !viewModel.isPractice {
                    countLabel(viewModel.remainingNew, "new", Tone.blue.ink)
                    countLabel(viewModel.remainingLearning, "learning", Tone.orange.ink)
                }
                countLabel(viewModel.remainingReview, viewModel.isPractice ? "left" : "review", Tone.green.ink)
                Spacer()
                Text("\(viewModel.reviewedCount) done")
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .background(Color.page)
    }

    private func countLabel(_ value: Int, _ title: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Text("\(value)")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)
            Text(title)
                .font(.footnote)
                .foregroundStyle(Color.ink2)
        }
    }
}

// MARK: - Card

/// One word. The front shows the word in the middle of the card; the answer
/// opens inside the same card, with the rating buttons underneath.
struct FlashcardView: View {
    let card: Word
    let kind: ReviewSessionViewModel.QueueKind
    let isShowingAnswer: Bool
    let intervalLabels: [ReviewRating: String]
    let isPractice: Bool
    let groupmates: [String]
    let onReveal: () -> Void
    let onRate: (ReviewRating) -> Void

    @State private var showRootHint = false
    @State private var showSentenceHint = false
    @State private var showMoreMnemonics = false

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: Radius.reviewCard, style: .continuous)
        VStack(spacing: 0) {
            Group {
                if isShowingAnswer {
                    ScrollView {
                        answer.padding(16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                } else {
                    front.padding(16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.card)
            .clipShape(cardShape)
            .overlay(cardShape.strokeBorder(Color.hairline, lineWidth: 1))
            .padding(.horizontal, 16)

            if isShowingAnswer {
                ratingBar
            } else {
                Button("Reveal", action: onReveal)
                    .buttonStyle(.primaryAction)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 8)
            }
        }
    }

    // MARK: Front

    private var front: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                kindTag
                if card.lapses > 0 {
                    TagView("Forgot \(card.lapses)×", tone: .red)
                }
                if card.tags.contains("leech") {
                    TagView("Stuck", tone: .red, systemImage: "arrow.triangle.2.circlepath")
                }
                Spacer(minLength: 0)
            }

            Spacer(minLength: 16)

            VStack(spacing: 12) {
                Text(card.term)
                    .font(.system(size: 42, weight: .bold, design: .serif))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                HStack(spacing: 10) {
                    if let phonetic = card.phoneticSpelling {
                        Text(phonetic)
                            .font(.body)
                            .foregroundStyle(Color.ink2)
                    }
                    PronounceButton(term: card.term, audioURL: card.pronunciationUrl)
                }
            }
            .frame(maxWidth: .infinity)

            Spacer(minLength: 16)

            hints
        }
    }

    private var kindTag: some View {
        if isPractice { return TagView("Practice") }
        switch kind {
        case .new:      return TagView("New", tone: .blue)
        case .learning: return TagView("Learning", tone: .orange)
        case .review:   return TagView("Review", tone: .green)
        }
    }

    // MARK: Hints (before reveal)

    private var hints: some View {
        VStack(spacing: 12) {
            if showSentenceHint, let sentence = card.contextSentence {
                Text(highlightedSentence(sentence, term: card.term, font: .callout))
                    .font(.callout)
                    .italic()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
            if showRootHint, let roots = card.roots, !roots.isEmpty {
                RootBreakdownView(roots: roots, compact: true)
                    .transition(.opacity)
            }
            HStack(spacing: 8) {
                if card.contextSentence != nil && !showSentenceHint {
                    hintButton("Sentence hint", systemImage: "text.quote") { showSentenceHint = true }
                }
                if !(card.roots ?? []).isEmpty && !showRootHint {
                    hintButton("Root hint", systemImage: "leaf") { showRootHint = true }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func hintButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation { action() }
        } label: {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.ink2)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Color.sunken, in: Capsule())
        }
        .buttonStyle(.pressable)
    }

    // MARK: Answer

    private var answer: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.term)
                        .font(.system(size: 26, weight: .bold, design: .serif))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Color.ink2)
                    }
                }
                Spacer(minLength: 0)
                PronounceButton(term: card.term, audioURL: card.pronunciationUrl)
            }

            meaning
                .padding(.top, 14)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.hairline).frame(height: 1)
                }

            if let roots = card.roots, !roots.isEmpty {
                rootsSection(roots)
            }

            if let best = card.bestMnemonic {
                mnemonicSection(best)
            }

            if !card.synonyms.isEmpty || !groupmates.isEmpty {
                relatedSection
            }
        }
    }

    /// "əb-ˈstre-p(ə-)rəs · adjective"
    private var subtitle: String {
        [card.phoneticSpelling, card.partOfSpeech.isEmpty ? nil : card.partOfSpeech]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private var meaning: some View {
        VStack(alignment: .leading, spacing: 8) {
            let details = (card.detailedMeanings ?? []).filter { !$0.definitions.isEmpty }
            if let sense = card.keySense, !sense.isEmpty {
                Eyebrow("GRE sense", color: Tone.blue.ink)
                Text(sense)
                    .font(.serif(.title3))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(details, id: \.self) { detail in
                    definitionLine(detail, showsPartOfSpeech: details.count > 1)
                }
            } else if let first = details.first, let definition = first.definitions.first {
                Text(definition)
                    .font(.serif(.title3))
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(details.dropFirst(), id: \.self) { detail in
                    definitionLine(detail, showsPartOfSpeech: true)
                }
            } else {
                Text(card.meaning)
                    .font(.serif(.title3))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let sentence = card.contextSentence ?? card.examples.first {
                Text(highlightedSentence("“\(sentence)”", term: card.term))
                    .font(.subheadline)
                    .italic()
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func definitionLine(_ detail: MeaningDetails, showsPartOfSpeech: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if showsPartOfSpeech {
                Text(detail.partOfSpeech)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tone.blue.ink)
            }
            Text(detail.definitions.first ?? "")
                .font(.subheadline)
                .foregroundStyle(Color.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func rootsSection(_ roots: [RootPart]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow("Roots", color: Tone.orange.ink, systemImage: "leaf")
            RootBreakdownView(roots: roots, compact: true)
            if let etymology = card.etymology, !etymology.isEmpty {
                Text(etymology)
                    .font(.caption)
                    .foregroundStyle(Color.ink2)
                    .lineLimit(3)
            }
        }
    }

    private func mnemonicSection(_ best: MnemonicItem) -> some View {
        let others = allMnemonics.filter { $0.mnemonic != best.mnemonic }
        let type = best.type ?? ""
        return VStack(alignment: .leading, spacing: 6) {
            Eyebrow(type.isEmpty ? "Mnemonic" : "Mnemonic · \(type)",
                    color: Tone.purple.ink, systemImage: "sparkles")
            Text(best.mnemonic)
                .font(.callout.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            if !best.explanation.isEmpty {
                Text(best.explanation)
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !others.isEmpty {
                if showMoreMnemonics {
                    ForEach(others, id: \.self) { item in
                        MnemonicRow(item: item)
                            .padding(.top, 8)
                    }
                }
                Button {
                    withAnimation(.snappy) { showMoreMnemonics.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(showMoreMnemonics ? "Show less" : "\(others.count) more")
                        Image(systemName: "chevron.down")
                            .rotationEffect(.degrees(showMoreMnemonics ? 180 : 0))
                    }
                }
                .buttonStyle(.quietAction(Tone.purple.ink))
            }
        }
        .mnemonicPanel()
    }

    private var relatedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !card.synonyms.isEmpty {
                Eyebrow("Synonyms")
                ChipCloud(items: Array(card.synonyms.prefix(5)))
            }
            if let group = card.meaningGroup, !groupmates.isEmpty {
                Eyebrow("Your “\(group)” words", color: Tone.teal.ink)
                    .padding(.top, card.synonyms.isEmpty ? 0 : 4)
                ChipCloud(items: Array(groupmates.prefix(6)), kind: .group)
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
        HStack(spacing: 8) {
            if isPractice {
                RatingButton(title: "Missed it", subtitle: nil, tone: .red) { onRate(.again) }
                RatingButton(title: "Got it", subtitle: nil, tone: .green) { onRate(.good) }
            } else {
                RatingButton(title: "Again", subtitle: intervalLabels[.again], tone: .red) { onRate(.again) }
                RatingButton(title: "Hard", subtitle: intervalLabels[.hard], tone: .orange) { onRate(.hard) }
                RatingButton(title: "Good", subtitle: intervalLabels[.good], tone: .green) { onRate(.good) }
                RatingButton(title: "Easy", subtitle: intervalLabels[.easy], tone: .blue) { onRate(.easy) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}

/// Calm tinted button with the next interval written out ("6 days").
struct RatingButton: View {
    let title: String
    let subtitle: String?
    let tone: Tone
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
        Button(action: action) {
            VStack(spacing: 1) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(tone.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(tone.fill, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(subtitle.map { "\(title), next in \($0)" } ?? title)
    }
}
