import SwiftUI
import Charts

// Cards shown on the dashboard. Each is a plain view fed by DashboardView.

private struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

extension View {
    func dashboardCard() -> some View { modifier(CardBackground()) }
}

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
                Text("Today").font(.title2.bold())
                Spacer()
                Text(Date(), format: .dateTime.weekday(.wide).day().month())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if counts.total > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(counts.total)")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                    Text(counts.total == 1 ? "card" : "cards")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Label("~\(counts.estimatedMinutes) min", systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    CountPill(title: "New", count: counts.new, color: .theme)
                    CountPill(title: "Learning", count: counts.learning, color: .orange)
                    CountPill(title: "Review", count: counts.review, color: .green)
                }

                Button(action: onStart) {
                    Text("Start review")
                        .font(.headline)
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.theme)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            } else if isEmptyCollection {
                Text("Add your first word with the + button, or add 10 words from the GRE list below.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("All caught up").font(.headline)
                        if let nextDue {
                            Text("Next card \(nextDue, format: .relative(presentation: .named))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if newWaiting > 0 {
                    Button(action: onExtraNew) {
                        Label("Learn 5 more new words", systemImage: "plus.circle")
                    }
                    .buttonStyle(.bordered)
                    .tint(.theme)
                }
            }
        }
        .dashboardCard()
    }
}

struct CountPill: View {
    let title: String
    let count: Int
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text("\(count)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(color)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("This week").font(.headline)
                Spacer()
                Text("\(studiedCount)/\(goal) days")
                    .font(.subheadline.bold())
                    .foregroundStyle(studiedCount >= goal ? Color.green : Color.secondary)
            }

            HStack(spacing: 0) {
                ForEach(Array(stats.weekDayKeys.enumerated()), id: \.offset) { index, key in
                    let studied = stats.studiedDayKeysThisWeek.contains(key)
                    let isToday = key == stats.todayKey
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(studied ? Color.theme : Color.gray.opacity(0.18))
                                .frame(width: 30, height: 30)
                            if studied {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(.black)
                            }
                            if isToday {
                                Circle()
                                    .stroke(Color.theme, lineWidth: 2)
                                    .frame(width: 36, height: 36)
                            }
                        }
                        .frame(width: 38, height: 38)
                        Text(stats.weekDayLabels.indices.contains(index) ? stats.weekDayLabels[index] : "")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            Divider()

            HStack {
                Metric(value: "\(stats.streak)", label: "day streak", systemImage: "flame.fill", color: .orange)
                Metric(value: stats.retention30d.map { "\(Int(($0 * 100).rounded()))%" } ?? "—",
                       label: "recall · 30d", systemImage: "brain.head.profile", color: .purple)
                Metric(value: "\(mastered)", label: "of \(total) mastered", systemImage: "checkmark.seal.fill", color: .green)
            }
        }
        .dashboardCard()
    }
}

struct Metric: View {
    let value: String
    let label: String
    let systemImage: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: systemImage).font(.caption).foregroundStyle(color)
                Text(value).font(.headline.monospacedDigit())
            }
            Text(label).font(.caption2).foregroundStyle(.secondary)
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
            HStack {
                Label("GRE goal", systemImage: "graduationcap.fill")
                    .font(.headline)
                Spacer()
                if let days = daysUntilTest {
                    Text("\(days) days left")
                        .font(.subheadline.bold())
                        .foregroundStyle(days < 30 ? Color.orange : Color.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: fraction)
                    .tint(.theme)
                Text("\(started) of \(target) words started")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let required = requiredPerDay {
                let onPace = currentPerDay >= required
                Label(onPace
                      ? "On pace: you need \(required) new words a day and you're set to \(currentPerDay)."
                      : "Behind pace: raise new words to \(required) a day in Settings to finish 2 weeks early.",
                      systemImage: onPace ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(onPace ? Color.green : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Set your test date in Settings to see the daily pace you need.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if remainingInList > 0 && newWaiting < 30 {
                HStack {
                    Button(action: onAddGRE) {
                        Label(isAdding ? "Adding…" : "Add 10 GRE words", systemImage: "text.badge.plus")
                    }
                    .buttonStyle(.bordered)
                    .tint(.theme)
                    .disabled(isAdding)
                    Spacer()
                    if let addProgress {
                        Text(addProgress).font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("\(remainingInList) left in the list").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .dashboardCard()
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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Next 7 days").font(.headline)
                Spacer()
                Text("\(forecast.reduce(0) { $0 + $1.count }) reviews")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Chart(bars) { bar in
                BarMark(x: .value("Day", bar.label), y: .value("Reviews", bar.count))
                    .foregroundStyle(bar.id == 0 ? Color.orange : Color.theme)
                    .cornerRadius(4)
                    .annotation(position: .top) {
                        if bar.count > 0 {
                            Text("\(bar.count)").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
            }
            .chartYAxis(.hidden)
            .frame(height: 110)
        }
        .dashboardCard()
    }
}

// MARK: - Hard words

struct HardWordsStrip: View {
    let words: [Word]
    let onOpen: (Word) -> Void
    let onPractice: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Hard words", systemImage: "flame.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Spacer()
                Button("Practice", action: onPractice)
                    .font(.subheadline.bold())
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(words) { word in
                        Button { onOpen(word) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(word.term)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(word.headlineMeaning)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if word.lapses > 0 {
                                    Text("forgot \(word.lapses)×")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.red)
                                }
                            }
                            .frame(width: 150, height: 96, alignment: .topLeading)
                            .padding(12)
                            .background(Color.orange.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text("Also on your home screen: long-press it → Edit → add the Kalima “Hard Words” widget.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .dashboardCard()
    }
}

// MARK: - Explore link

struct ExploreRow: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "leaf.fill")
                .font(.title3)
                .foregroundStyle(.orange)
                .frame(width: 36, height: 36)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Roots & meaning groups").font(.headline)
                Text("Learn words in families — great for Sentence Equivalence")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .dashboardCard()
    }
}

// MARK: - Signing warning

struct SigningBanner: View {
    let expiry: Date

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("App signing ends \(expiry, format: .relative(presentation: .named))")
                    .font(.subheadline.bold())
                Text("Keep your Mac awake on the same Wi-Fi so the auto-refresh can reinstall Kalima, or plug in and press Run in Xcode. Your words are safe either way.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Word list

struct WordListHeader: View {
    @Binding var filter: WordFilter
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your words (\(count))")
                .font(.title3.bold())
                .padding(.top, 6)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WordFilter.allCases) { item in
                        Button {
                            withAnimation(.snappy) { filter = item }
                        } label: {
                            Text(item.rawValue)
                                .font(.subheadline.bold())
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(filter == item ? Color.theme : Color(uiColor: .secondarySystemGroupedBackground))
                                .foregroundStyle(filter == item ? Color.black : Color.primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WordRow: View {
    let word: Word

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(word.term.capitalized)
                        .font(.headline)
                    if word.isHard {
                        Image(systemName: "flame.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                Text(word.headlineMeaning)
                    .font(.caption)
                    .lineLimit(2)
                    .foregroundColor(.secondary)
                if let roots = word.rootsSummary {
                    Text(roots)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(word.srsData.cardStatus.displayName.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(word.srsData.cardStatus.color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(word.srsData.cardStatus.color.opacity(0.12))
                .cornerRadius(6)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }
}
