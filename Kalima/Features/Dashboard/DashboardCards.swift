import SwiftUI
import Charts

// Cards shown on the dashboard. Each is a plain view fed by DashboardView.
// They all use the shared card surface and header (UI/Theme.swift, UI/Components.swift).

// MARK: - Today

struct TodayCard: View {
    let counts: StudyPlanner.Counts
    let newWaiting: Int
    let nextDue: Date?
    let isEmptyCollection: Bool
    let onStart: () -> Void
    let onExtraNew: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today").brandHeading(.title2)
                Spacer()
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
            }

            if counts.total > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(counts.total)")
                        .font(.system(size: 52, weight: .bold, design: .serif))
                    Text(counts.total == 1 ? "word" : "words")
                        .font(.body)
                        .foregroundStyle(Color.ink2)
                    Spacer()
                    Label("about \(counts.estimatedMinutes) min", systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                }

                StatStrip(items: [
                    StatItem(value: "\(counts.new)", label: "New", color: Tone.blue.ink),
                    StatItem(value: "\(counts.learning)", label: "Learning", color: Tone.orange.ink),
                    StatItem(value: "\(counts.review)", label: "Review", color: Tone.green.ink),
                ])

                Button("Start review", action: onStart)
                    .buttonStyle(.primaryAction)
            } else if isEmptyCollection {
                Text("Add your first word with +, or add 10 from the GRE list below.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(Tone.green.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        StopHeadline(text: "All caught up", font: .serif(.title3))
                        if let nextDue {
                            Text("Next review \(nextDue, format: .relative(presentation: .named))")
                                .font(.subheadline)
                                .foregroundStyle(Color.ink2)
                        }
                    }
                }
                if newWaiting > 0 {
                    Button(action: onExtraNew) {
                        Label("Learn 5 more today", systemImage: "plus")
                    }
                    .buttonStyle(.secondaryAction)
                }
            }
        }
        .cardSurface()
    }
}

// MARK: - Week rhythm

struct WeekCard: View {
    let stats: DashboardStats
    let goal: Int
    let mastered: Int
    let total: Int

    private var studiedCount: Int { stats.studiedDayKeysThisWeek.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader("This week") {
                Text("\(studiedCount) of \(goal) days")
                    .fontWeight(.semibold)
                    .foregroundStyle(studiedCount >= goal ? Tone.green.ink : Color.ink2)
            }

            HStack(spacing: 0) {
                ForEach(Array(stats.weekDayKeys.enumerated()), id: \.offset) { index, key in
                    let studied = stats.studiedDayKeysThisWeek.contains(key)
                    let isToday = key == stats.todayKey
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(studied ? Color.theme : Color.sunken)
                                .frame(width: 32, height: 32)
                            if studied {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.black)
                            }
                            if isToday {
                                Circle()
                                    .stroke(Color.theme, lineWidth: 2)
                                    .frame(width: 38, height: 38)
                            }
                        }
                        .frame(width: 40, height: 40)
                        Text(stats.weekDayLabels.indices.contains(index) ? stats.weekDayLabels[index] : "")
                            .font(.caption)
                            .fontWeight(isToday ? Font.Weight.semibold : Font.Weight.regular)
                            .foregroundStyle(isToday ? Color.primary : Color.ink2)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(studied ? "Studied" : "Not studied")
                }
            }

            HStack(alignment: .top) {
                Metric(value: "\(stats.streak)", label: "day streak", systemImage: "flame.fill", color: Tone.orange.ink)
                Metric(value: stats.retention30d.map { "\(Int(($0 * 100).rounded()))%" } ?? "—",
                       label: "recall, 30 days", systemImage: "waveform.path.ecg", color: Tone.purple.ink)
                Metric(value: "\(mastered)", label: "of \(total) mastered", systemImage: "checkmark.circle", color: Tone.green.ink)
            }
            .padding(.top, 12)
            .overlay(alignment: .top) {
                Rectangle().fill(Color.hairline).frame(height: 1)
            }
        }
        .cardSurface()
    }
}

struct Metric: View {
    let value: String
    let label: String
    let systemImage: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(color)
                Text(value)
                    .font(.headline.monospacedDigit())
            }
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - GRE goal

struct GoalCard: View {
    let started: Int
    let target: Int
    let daysUntilTest: Int?
    let requiredPerDay: Int?
    let currentPerDay: Int
    let remainingInList: Int
    let newWaiting: Int
    let isAdding: Bool
    let addProgress: String?
    let onAddGRE: () -> Void

    private var fraction: Double { target > 0 ? min(1, Double(started) / Double(target)) : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("GRE goal", systemImage: "graduationcap.fill", tone: .blue) {
                if let days = daysUntilTest {
                    Text("\(days) days left")
                        .fontWeight(days < 30 ? Font.Weight.semibold : Font.Weight.regular)
                        .foregroundStyle(days < 30 ? Tone.orange.ink : Color.ink2)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: fraction)
                    .tint(Color.theme)
                Text("\(started) of \(target) words started")
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
            }

            if let required = requiredPerDay {
                let onPace = currentPerDay >= required
                Label(onPace
                      ? "On pace. You need \(required) new words a day and you're set to \(currentPerDay)."
                      : "Behind pace. Set new words to \(required) a day in Settings to finish two weeks early.",
                      systemImage: onPace ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(onPace ? Tone.green.ink : Tone.orange.ink)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Set your test date in Settings to see the daily pace you need.")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
            }

            if remainingInList > 0 && newWaiting < 30 {
                HStack(spacing: 12) {
                    Button(action: onAddGRE) {
                        Label(isAdding ? "Adding…" : "Add 10 GRE words", systemImage: "plus")
                    }
                    .buttonStyle(.secondaryAction)
                    .disabled(isAdding)
                    Text(addProgress ?? "\(remainingInList) left in the list")
                        .font(.footnote)
                        .foregroundStyle(Color.ink2)
                }
            }
        }
        .cardSurface()
    }
}

// MARK: - Forecast

struct ForecastCard: View {
    let forecast: [(date: Date, count: Int)]

    private struct Bar: Identifiable {
        let id: Int
        let label: String
        let count: Int
    }

    private var bars: [Bar] {
        forecast.enumerated().map { index, item in
            let label = index == 0 ? "Today" : item.date.formatted(.dateTime.weekday(.abbreviated))
            return Bar(id: index, label: label, count: item.count)
        }
    }

    private var total: Int { forecast.reduce(0) { $0 + $1.count } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Next 7 days") {
                Text("\(total) reviews")
            }
            Chart(bars) { bar in
                BarMark(x: .value("Day", bar.label), y: .value("Reviews", bar.count))
                    .foregroundStyle(bar.id == 0 ? Color.themeInk : Color.theme.opacity(0.45))
                    .cornerRadius(6)
                    .annotation(position: .top) {
                        if bar.count > 0 {
                            Text("\(bar.count)")
                                .font(.caption2)
                                .foregroundStyle(Color.ink2)
                        }
                    }
            }
            .chartYAxis(.hidden)
            .frame(height: 110)
        }
        .cardSurface()
    }
}

// MARK: - Hard words

struct HardWordsStrip: View {
    let words: [Word]
    let onOpen: (Word) -> Void
    let onPractice: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader("Hard words", systemImage: "flame.fill", tone: .red) {
                Button("Practice", action: onPractice)
                    .buttonStyle(.quietAction)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(words) { word in
                        Button { onOpen(word) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(word.term)
                                    .font(.serif(.headline))
                                    .foregroundStyle(Color.primary)
                                    .lineLimit(1)
                                Text(word.headlineMeaning)
                                    .font(.footnote)
                                    .foregroundStyle(Color.ink2)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if word.lapses > 0 {
                                    TagView("Forgot \(word.lapses)×", tone: .red)
                                }
                            }
                            .frame(width: 150, height: 104, alignment: .topLeading)
                            .padding(12)
                            .background(Color.sunken, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .scrollClipDisabled()
            Text("Keep these in sight with the kalima widget: long-press the home screen, then Edit, then Add Widget.")
                .font(.caption)
                .foregroundStyle(Color.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardSurface()
    }
}

// MARK: - Explore link

struct ExploreRow: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "leaf.fill")
                .font(.title3)
                .foregroundStyle(Tone.orange.ink)
                .frame(width: 40, height: 40)
                .background(Tone.orange.fill, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Roots and meaning groups").brandHeading()
                Text("Learn words in families, the way Sentence Equivalence tests them")
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ink2)
        }
        .cardSurface()
    }
}

// MARK: - Signing warning

struct SigningBanner: View {
    let expiry: Date

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Tone.orange.ink)
            VStack(alignment: .leading, spacing: 4) {
                Text("App signing ends \(expiry, format: .relative(presentation: .named))")
                    .font(.subheadline.bold())
                    .foregroundStyle(Tone.orange.ink)
                Text("Keep your Mac awake on the same Wi-Fi so the auto-refresh can reinstall kalima, or plug in and press Run in Xcode. Your words are safe either way.")
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tone.orange.fill, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

// MARK: - Word list

struct WordListHeader: View {
    @Binding var filter: WordFilter
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Your words").brandHeading(.title2)
                Text("\(count)")
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
            }
            .padding(.top, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WordFilter.allCases) { item in
                        let selected = filter == item
                        Button {
                            withAnimation(.snappy) { filter = item }
                        } label: {
                            Text(item.rawValue)
                                .font(.subheadline.weight(selected ? Font.Weight.semibold : Font.Weight.medium))
                                .foregroundStyle(selected ? Color.black : Color.primary)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 36)
                                .background(selected ? Color.theme : Color.card, in: Capsule())
                                .overlay(Capsule().strokeBorder(selected ? Color.clear : Color.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.pressable)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .scrollClipDisabled()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One row of the word list. DashboardView stacks the rows inside one card;
/// every row after the first draws a hairline above itself.
struct WordRow: View {
    let word: Word
    var showsSeparator: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(word.term)
                        .font(.serif(.headline))
                    if word.isHard {
                        Image(systemName: "flame.fill")
                            .font(.caption)
                            .foregroundStyle(Tone.red.ink)
                            .accessibilityLabel("Hard word")
                    }
                }
                Text(word.headlineMeaning)
                    .font(.footnote)
                    .lineLimit(1)
                    .foregroundStyle(Color.ink2)
                if let roots = word.roots, !roots.isEmpty {
                    Text(roots.map(\.display).joined(separator: " + "))
                        .font(.caption)
                        .foregroundStyle(Tone.orange.ink)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            StatusTag(status: word.srsData.cardStatus)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.ink2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if showsSeparator {
                Rectangle().fill(Color.hairline).frame(height: 1).padding(.leading, 16)
            }
        }
    }
}
