import SwiftUI

// Shared building blocks. Tokens (colours, tones, radii, button styles) are in
// Theme.swift; the component guide is docs/BRAND.md.

// MARK: - Flow layout (wrapping chips)

struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + lineSpacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Labels

/// Small caps label above a group: "SAME ROOT", "SYNONYMS", "GRE SENSE".
struct Eyebrow: View {
    let text: String
    var color: Color
    var systemImage: String?

    init(_ text: String, color: Color = .ink2, systemImage: String? = nil) {
        self.text = text
        self.color = color
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.caption2.weight(.semibold))
        .tracking(0.6)
        .textCase(.uppercase)
        .foregroundStyle(color)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Labels a word: status, part of speech, meaning group, "Forgot 2×".
struct TagView: View {
    let text: String
    var tone: Tone
    var systemImage: String?

    init(_ text: String, tone: Tone = .neutral, systemImage: String? = nil) {
        self.text = text
        self.tone = tone
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).imageScale(.small)
            }
            Text(text).lineLimit(1)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tone.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(tone.fill, in: Capsule())
    }
}

/// Part of speech as a blue tag: "adjective".
struct POSBadge: View {
    let text: String
    var body: some View {
        TagView(text.lowercased(), tone: .blue)
    }
}

/// A status tag for a word's place in the schedule.
struct StatusTag: View {
    let status: CardStatus
    var body: some View {
        TagView(status.displayName, tone: status.tone)
    }
}

// MARK: - Card header

/// Every card starts with this: tone icon, serif title, optional detail or
/// action on the right.
struct CardHeader<Trailing: View>: View {
    let title: String
    let systemImage: String?
    let tone: Tone?
    let trailing: Trailing

    init(_ title: String, systemImage: String? = nil, tone: Tone? = nil,
         @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tone?.ink ?? Color.ink2)
                    .accessibilityHidden(true)
            }
            Text(title)
                .brandHeading()
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
                .font(.subheadline)
                .foregroundStyle(Color.ink2)
        }
    }
}

extension CardHeader where Trailing == EmptyView {
    init(_ title: String, systemImage: String? = nil, tone: Tone? = nil) {
        self.init(title, systemImage: systemImage, tone: tone) { EmptyView() }
    }
}

/// A card with the standard header and content below it.
struct SectionCard<Trailing: View, Content: View>: View {
    let header: CardHeader<Trailing>
    let content: Content

    init(_ title: String, systemImage: String? = nil, tone: Tone? = nil,
         @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.header = CardHeader(title, systemImage: systemImage, tone: tone, trailing: trailing)
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            content
        }
        .cardSurface()
    }
}

extension SectionCard where Trailing == EmptyView {
    init(_ title: String, systemImage: String? = nil, tone: Tone? = nil,
         @ViewBuilder content: () -> Content) {
        self.init(title, systemImage: systemImage, tone: tone, trailing: { EmptyView() }, content: content)
    }
}

// MARK: - Word chips

/// A word as a chip.
/// `.plain` just shows it, `.inList` is already in your list, `.add` is tapped
/// to add it, `.group` is one of your words in the same meaning group.
struct WordChip: View {
    enum Kind { case plain, inList, add, group }

    let text: String
    var kind: Kind

    init(_ text: String, kind: Kind = .plain) {
        self.text = text
        self.kind = kind
    }

    var body: some View {
        HStack(spacing: 5) {
            if kind == .inList {
                Image(systemName: "checkmark").font(.caption.weight(.bold))
            } else if kind == .add {
                Image(systemName: "plus").font(.caption.weight(.bold)).foregroundStyle(Color.ink2)
            }
            Text(text).font(.subheadline).lineLimit(1)
        }
        .foregroundStyle(textColor)
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background { chipBackground }
    }

    private var textColor: Color {
        switch kind {
        case .plain, .add: return Color.ink
        case .inList:      return Tone.green.ink
        case .group:       return Tone.teal.ink
        }
    }

    @ViewBuilder private var chipBackground: some View {
        switch kind {
        case .plain:  Capsule().fill(Color.sunken)
        case .inList: Capsule().fill(Tone.green.fill)
        case .group:  Capsule().fill(Tone.teal.fill)
        case .add:    Capsule().strokeBorder(Color.ink2.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
    }
}

struct ChipCloud: View {
    let items: [String]
    var kind: WordChip.Kind = .plain

    var body: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(items, id: \.self) { WordChip($0, kind: kind) }
        }
    }
}

// MARK: - Roots

/// "ob-  +  strep  +  -ous" with each part's meaning underneath.
struct RootBreakdownView: View {
    let roots: [RootPart]
    var compact: Bool = false

    var body: some View {
        FlowLayout(spacing: 6, lineSpacing: 8) {
            ForEach(Array(roots.enumerated()), id: \.offset) { index, root in
                HStack(spacing: 6) {
                    if index > 0 {
                        Text("+")
                            .font(.subheadline)
                            .foregroundStyle(Color.ink2)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(root.display)
                            .font(Font.system(compact ? Font.TextStyle.headline : Font.TextStyle.title3,
                                              design: .serif).weight(.bold))
                            .foregroundStyle(Tone.orange.ink)
                        if !root.meaning.isEmpty {
                            Text(root.meaning)
                                .font(compact ? Font.caption : Font.footnote)
                                .foregroundStyle(Color.ink2)
                                .lineLimit(2)
                        }
                    }
                    .padding(.horizontal, compact ? 10 : 12)
                    .padding(.vertical, compact ? 6 : 8)
                    .background(Color.sunken, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
                }
            }
        }
    }
}

/// Roots + origin story + family, used on the word page and the add sheet.
struct RootsSection: View {
    let roots: [RootPart]
    let etymology: String?
    let family: [String]
    var familyInCollection: Set<String> = []
    /// Called with a family word that isn't in your list yet. nil = not tappable.
    var onAdd: ((String) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !roots.isEmpty {
                RootBreakdownView(roots: roots)
            }
            if let etymology, !etymology.isEmpty {
                Text(etymology)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !family.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow("Same root")
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(family, id: \.self) { word in
                            familyChip(word)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func familyChip(_ word: String) -> some View {
        if familyInCollection.contains(word.lowercased()) {
            WordChip(word, kind: .inList)
        } else if let onAdd {
            Button { onAdd(word) } label: {
                WordChip(word, kind: .add)
            }
            .buttonStyle(.pressable)
            .accessibilityLabel("Add \(word)")
        } else {
            WordChip(word)
        }
    }
}

// MARK: - Mnemonics

struct MnemonicRow: View {
    let item: MnemonicItem
    var isPersonal: Bool = false
    var isPinned: Bool = false
    var onPin: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                if isPersonal {
                    Eyebrow("Yours", color: Tone.blue.ink)
                } else if let type = item.type, !type.isEmpty {
                    Eyebrow(type, color: Tone.purple.ink)
                }
                Text(item.mnemonic)
                    .font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !item.explanation.isEmpty {
                    Text(item.explanation)
                        .font(.footnote)
                        .foregroundStyle(Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let onPin {
                Button(action: onPin) {
                    Image(systemName: isPinned ? "star.fill" : "star")
                        .font(.body)
                        .foregroundStyle(isPinned ? Color.stop : Color.ink2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .padding(.top, -10)
                .padding(.trailing, -10)
                .accessibilityLabel(isPinned ? "Shown on the review card" : "Show this on the review card")
            }
        }
    }
}

// MARK: - Stats

struct StatItem {
    let value: String
    let label: String
    var color: Color = .primary
}

/// Two to four numbers side by side on a sunken strip.
struct StatStrip: View {
    let items: [StatItem]
    var centered: Bool = true

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                VStack(alignment: centered ? HorizontalAlignment.center : HorizontalAlignment.leading, spacing: 1) {
                    Text(item.value)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(item.color)
                    Text(item.label)
                        .font(.caption)
                        .foregroundStyle(Color.ink2)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: centered ? Alignment.center : Alignment.leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .overlay(alignment: .leading) {
                    if index > 0 {
                        Rectangle()
                            .fill(Color.hairline)
                            .frame(width: 1)
                            .padding(.vertical, 8)
                    }
                }
            }
        }
        .background(Color.sunken, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
    }
}

// MARK: - Pronunciation

/// Round speaker button. Plays the dictionary audio (or ElevenLabs / system voice).
struct PronounceButton: View {
    let term: String
    let audioURL: URL?
    var size: CGFloat = 44
    var fill: Color = .sunken

    @ObservedObject private var pronunciation = PronunciationService.shared

    var body: some View {
        Button {
            if pronunciation.isPlaying {
                pronunciation.stopAll()
            } else {
                pronunciation.speak(word: term, audioURL: audioURL)
            }
        } label: {
            Image(systemName: pronunciation.isPlaying ? "stop.fill" : "speaker.wave.2")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.themeInk)
                .frame(width: size, height: size)
                .background(fill, in: Circle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(pronunciation.isPlaying ? "Stop" : "Pronounce")
    }
}

// MARK: - Sentences

/// Bolds the word (or its inflected form) inside an example sentence.
func highlightedSentence(_ sentence: String, term: String, font: Font = .subheadline) -> AttributedString {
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
        emphasis.font = font.bold().italic()
        emphasis.foregroundColor = Color.primary
        text[range].mergeAttributes(emphasis)
    }
    return text
}
