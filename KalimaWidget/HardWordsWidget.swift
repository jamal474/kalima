import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Widget

struct HardWordsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: KalimaShared.widgetKind,
                               intent: HardWordsConfigIntent.self,
                               provider: HardWordsProvider()) { entry in
            HardWordsWidgetView(entry: entry)
        }
        .configurationDisplayName("Hard Words")
        .description("The words you struggle with most, rotating through the day.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Timeline

struct HardWordsEntry: TimelineEntry {
    let date: Date
    let word: WidgetWord?
    let upcoming: [WidgetWord]
    let position: Int
    let total: Int
    let dueCount: Int
    let quizMode: Bool
    let revealed: Bool

    static let sample = HardWordsEntry(
        date: Date(),
        word: WidgetWord(id: UUID(), term: "obstreperous", partOfSpeech: "adjective",
                         meaning: "noisy and hard to control",
                         hint: "OB-STREP-erous → an OBStacle with a STREP throat yelling",
                         roots: "ob (against) + strep (make noise)", lapses: 2),
        upcoming: [
            WidgetWord(id: UUID(), term: "laconic", partOfSpeech: "adjective", meaning: "using very few words",
                       hint: nil, roots: nil, lapses: 1),
            WidgetWord(id: UUID(), term: "obdurate", partOfSpeech: "adjective", meaning: "stubbornly refusing to change",
                       hint: nil, roots: nil, lapses: 1)
        ],
        position: 1, total: 12, dueCount: 18, quizMode: false, revealed: false
    )
}

struct HardWordsProvider: AppIntentTimelineProvider {
    /// Each word stays up for this long before the next one rotates in.
    private static let slot: TimeInterval = 30 * 60

    func placeholder(in context: Context) -> HardWordsEntry { .sample }

    func snapshot(for configuration: HardWordsConfigIntent, in context: Context) async -> HardWordsEntry {
        if context.isPreview { return .sample }
        return entries(for: configuration, count: 1).first ?? .sample
    }

    func timeline(for configuration: HardWordsConfigIntent, in context: Context) async -> Timeline<HardWordsEntry> {
        Timeline(entries: entries(for: configuration, count: 12), policy: .atEnd)
    }

    private func entries(for configuration: HardWordsConfigIntent, count: Int) -> [HardWordsEntry] {
        let now = Date()
        let snapshot = WidgetStore.read()
        let words = snapshot?.hardWords ?? []
        guard !words.isEmpty else {
            return [HardWordsEntry(date: now, word: nil, upcoming: [], position: 0, total: 0,
                                   dueCount: snapshot?.dueCount ?? 0, quizMode: configuration.quizMode,
                                   revealed: false)]
        }
        let offset = WidgetStore.offset
        let revealedID = WidgetStore.revealedID
        let currentSlot = Int(now.timeIntervalSince1970 / Self.slot)

        return (0..<count).map { step in
            let date = step == 0 ? now : Date(timeIntervalSince1970: Double(currentSlot + step) * Self.slot)
            let index = ((currentSlot + step + offset) % words.count + words.count) % words.count
            let word = words[index]
            let upcoming = (1...4).map { words[(index + $0) % words.count] }.filter { $0.id != word.id }
            return HardWordsEntry(
                date: date, word: word, upcoming: Array(upcoming.prefix(4)),
                position: index + 1, total: words.count,
                dueCount: snapshot?.dueCount ?? 0,
                quizMode: configuration.quizMode,
                revealed: step == 0 && revealedID == word.id.uuidString
            )
        }
    }
}

// MARK: - Views

private let themeColor = Color(red: 0.384, green: 0.564, blue: 0.764)

struct HardWordsWidgetView: View {
    let entry: HardWordsEntry
    @Environment(\.widgetFamily) private var family

    private var showMeaning: Bool { !entry.quizMode || entry.revealed }

    var body: some View {
        Group {
            if let word = entry.word {
                switch family {
                case .accessoryInline:
                    Text("\(word.term) — \(showMeaning ? word.meaning : "tap to recall")")
                case .accessoryRectangular:
                    rectangular(word)
                case .systemSmall:
                    small(word)
                case .systemLarge:
                    large(word)
                default:
                    medium(word)
                }
            } else {
                empty
            }
        }
        .widgetURL(entry.word.map { KalimaShared.wordURL($0.id) } ?? KalimaShared.reviewURL)
        .containerBackground(for: .widget) {
            if family == .accessoryRectangular || family == .accessoryInline {
                Color.clear
            } else {
                LinearGradient(colors: [themeColor.opacity(0.22), Color(.systemBackground)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    // MARK: Families

    private func rectangular(_ word: WidgetWord) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(word.term).font(.headline).widgetAccentable()
            Text(showMeaning ? word.meaning : "What does it mean?")
                .font(.caption)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func small(_ word: WidgetWord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            label
            Spacer(minLength: 0)
            Text(word.term)
                .font(.system(.title3, design: .serif).bold())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if showMeaning {
                Text(word.meaning)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            } else {
                revealButton(word)
            }
            Spacer(minLength: 0)
            if word.lapses > 0 {
                Text("forgot \(word.lapses)×").font(.caption2.bold()).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ word: WidgetWord) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                label
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(word.term)
                        .font(.system(.title2, design: .serif).bold())
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(shortPOS(word.partOfSpeech))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if showMeaning {
                    Text(word.meaning)
                        .font(.subheadline)
                        .lineLimit(2)
                    if let hint = word.hint ?? word.roots {
                        Text(hint)
                            .font(.caption)
                            .italic()
                            .foregroundStyle(.purple)
                            .lineLimit(2)
                    }
                } else {
                    Text("Recall the meaning, then reveal.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                footer
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 8) {
                if !showMeaning { revealButton(word) }
                nextButton
            }
        }
    }

    private func large(_ word: WidgetWord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                label
                Spacer()
                nextButton
            }
            Text(word.term)
                .font(.system(.largeTitle, design: .serif).bold())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if showMeaning {
                Text(word.meaning).font(.body).lineLimit(3)
                if let roots = word.roots {
                    Label(roots, systemImage: "leaf").font(.caption).foregroundStyle(.orange).lineLimit(2)
                }
                if let hint = word.hint {
                    Label(hint, systemImage: "sparkles").font(.caption).foregroundStyle(.purple).lineLimit(3)
                }
            } else {
                revealButton(word)
            }
            Divider().padding(.vertical, 2)
            Text("ALSO TRICKY").font(.caption2.bold()).foregroundStyle(.secondary)
            ForEach(entry.upcoming) { other in
                Link(destination: KalimaShared.wordURL(other.id)) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(other.term).font(.subheadline.bold())
                        Text(entry.quizMode ? "" : other.meaning)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
            Spacer(minLength: 0)
            footer
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            label
            Spacer(minLength: 0)
            Text(family == .accessoryInline ? "kalima: no hard words yet" : "No hard words yet")
                .font(.headline)
            if family != .accessoryInline {
                Text(entry.dueCount > 0 ? "\(entry.dueCount) words due — open kalima to review."
                                        : "Words you miss will show up here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Pieces

    private var label: some View {
        Label("HARD WORD", systemImage: "flame.fill")
            .font(.caption2.bold())
            .foregroundStyle(.orange)
    }

    private var footer: some View {
        HStack {
            if entry.total > 0 {
                Text("\(entry.position)/\(entry.total)")
            }
            Spacer()
            if entry.dueCount > 0 {
                Text("\(entry.dueCount) due")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private var nextButton: some View {
        Button(intent: NextHardWordIntent()) {
            Image(systemName: "arrow.right")
                .font(.subheadline.bold())
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(themeColor)
    }

    private func revealButton(_ word: WidgetWord) -> some View {
        Button(intent: RevealHardWordIntent(wordID: word.id.uuidString)) {
            Label("Reveal", systemImage: "eye")
                .font(.caption.bold())
        }
        .buttonStyle(.bordered)
        .tint(themeColor)
    }

    private func shortPOS(_ pos: String) -> String {
        pos.components(separatedBy: ",").first?
            .replacingOccurrences(of: "adjective", with: "adj.")
            .replacingOccurrences(of: "adverb", with: "adv.")
            .replacingOccurrences(of: "noun", with: "n.")
            .replacingOccurrences(of: "verb", with: "v.") ?? pos
    }
}
