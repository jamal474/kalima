import SwiftUI
import SwiftData

/// Home screen: today's plan, progress, hard words, and your word list.
struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Word.term) private var allWords: [Word]
    @ObservedObject var auth = AuthManager.shared

    @State private var stats = DashboardStats()
    @State private var newQuota = StudySettings.newPerDay
    @State private var sheet: DashboardSheet?
    @State private var path = NavigationPath()
    @State private var searchText = ""
    @State private var filter: WordFilter = .all
    @State private var greBank = GREWordBank.shared
    @State private var wordToDelete: Word?

    // MARK: Derived

    private var counts: StudyPlanner.Counts {
        StudyPlanner.counts(words: allWords, newQuota: newQuota)
    }
    private var newWaitingBeyondQuota: Int {
        max(0, StudyPlanner.newWordsWaiting(allWords) - counts.new)
    }
    private var hardWords: [Word] { StudyPlanner.hardWords(allWords, limit: 12) }
    private var masteredCount: Int { allWords.filter { ($0.srsData.stability ?? 0) >= 21 }.count }
    private var startedCount: Int { allWords.filter { !$0.srsData.isNew }.count }
    private var nextDue: Date? {
        let now = Date()
        return allWords.compactMap { w -> Date? in
            guard !w.srsData.isNew, let d = w.srsData.nextReviewDate, d > now else { return nil }
            return d
        }.min()
    }
    private var hasExploreContent: Bool {
        allWords.contains { !($0.roots ?? []).isEmpty || $0.meaningGroup != nil }
    }

    private var filteredWords: [Word] {
        var result = allWords
        if !searchText.isEmpty {
            result = result.filter {
                $0.term.localizedCaseInsensitiveContains(searchText)
                || $0.meaning.localizedCaseInsensitiveContains(searchText)
                || ($0.roots ?? []).contains { $0.part.localizedCaseInsensitiveContains(searchText) }
            }
        }
        return result.filter { filter.matches($0) }
    }

    // MARK: Body

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 16) {
                    VStack(spacing: 8) {
                        header
                        searchField
                    }
                    if searchText.isEmpty {
                        overview
                    }
                    wordList
                    Color.clear.frame(height: 90)   // room for the + button
                }
                .padding(.horizontal, 16)
            }
            .scrollDismissesKeyboard(.immediately)
            .pageBackground()
            .navigationTitle("kalima")
            // The wordmark header replaces the bar here; pushed pages keep theirs.
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
            .overlay(alignment: .bottomTrailing) { addButton }
            .sheet(item: $sheet, onDismiss: afterSheet) { sheet in
                switch sheet {
                case .review(let extra): ReviewSessionView(mode: .scheduled(extraNew: extra))
                case .practice(let words): ReviewSessionView(mode: .practice(words))
                case .addWord(let query): AddWordView(initialQuery: query)
                case .settings: SettingsView()
                }
            }
            .confirmationDialog("Delete “\(wordToDelete?.term ?? "")”?", isPresented: Binding(
                get: { wordToDelete != nil }, set: { if !$0 { wordToDelete = nil } }
            ), titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let word = wordToDelete { WordActions.delete(word, context: modelContext) }
                    wordToDelete = nil
                }
            }
            .task { await startup() }
            .onChange(of: auth.isLoggedIn) { _, isLoggedIn in
                if isLoggedIn { Task { await cloudSync() } }
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    refresh()
                case .background:
                    WidgetPublisher.publish(context: modelContext)
                    Task { await FirebaseService.shared.syncChanged(context: modelContext) }
                default:
                    break
                }
            }
            .onOpenURL(perform: handle)
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var overview: some View {
        if SigningStatus.isExpiringSoon, let expiry = SigningStatus.expirationDate {
            SigningBanner(expiry: expiry)
        }

        TodayCard(
            counts: counts,
            newWaiting: newWaitingBeyondQuota,
            nextDue: nextDue,
            isEmptyCollection: allWords.isEmpty,
            onStart: { sheet = .review(extraNew: 0) },
            onExtraNew: { sheet = .review(extraNew: 5) }
        )

        if !allWords.isEmpty {
            WeekCard(stats: stats, goal: StudySettings.weeklyGoalDays,
                     mastered: masteredCount, total: allWords.count)
        }

        goalCard

        if allWords.contains(where: { !$0.srsData.isNew }) {
            ForecastCard(forecast: StudyPlanner.forecast(words: allWords))
        }

        if !hardWords.isEmpty {
            HardWordsStrip(
                words: hardWords,
                onOpen: { path.append($0) },
                onPractice: { sheet = .practice(StudyPlanner.hardWords(allWords, limit: 30)) }
            )
        }

        if hasExploreContent {
            NavigationLink {
                ExploreView()
            } label: {
                ExploreRow()
            }
            .buttonStyle(.plain)
        }
    }

    private var goalCard: some View {
        let progress: String? = greBank.isAdding ? "\(greBank.added)/\(greBank.target)" : greBank.message
        return GoalCard(
            started: startedCount,
            target: StudySettings.targetWords,
            daysUntilTest: StudySettings.daysUntilTest,
            requiredPerDay: StudySettings.requiredNewPerDay(startedWords: startedCount),
            currentPerDay: StudySettings.newPerDay,
            remainingInList: greBank.remaining(existing: allWords),
            newWaiting: StudyPlanner.newWordsWaiting(allWords),
            isAdding: greBank.isAdding,
            addProgress: progress,
            onAddGRE: { greBank.addNext(10, context: modelContext) }
        )
    }

    @ViewBuilder
    private var wordList: some View {
        if !allWords.isEmpty {
            let words = filteredWords
            WordListHeader(filter: $filter, count: words.count)
            if words.isEmpty {
                if searchText.isEmpty {
                    Text("No words here yet.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                        .padding(.vertical, 24)
                } else {
                    ContentUnavailableView.search(text: searchText)
                        .padding(.vertical, 30)
                }
            } else {
                // One card holding every row.
                let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                LazyVStack(spacing: 0) {
                    ForEach(Array(words.enumerated()), id: \.element.id) { index, word in
                        NavigationLink(value: word) {
                            WordRow(word: word, showsSeparator: index > 0)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) { wordToDelete = word } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .background(Color.card, in: shape)
                .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
            }
        }
    }

    // MARK: Pieces

    /// "kalima." and the profile button, in place of a navigation bar.
    private var header: some View {
        HStack {
            Wordmark(size: 36)
            Spacer()
            profileButton
        }
        .padding(.top, 8)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.ink2)
            TextField("Search words, meanings, roots", text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.ink2)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Color.field, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
    }

    private var addButton: some View {
        Button {
            sheet = .addWord("")
        } label: {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.black)
                .frame(width: 60, height: 60)
                .background(Color.theme, in: Circle())
                .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
        }
        .buttonStyle(.pressable)
        .padding(.trailing, 20)
        .padding(.bottom, 20)
        .accessibilityLabel("Add a word")
    }

    private var profileButton: some View {
        Button { sheet = .settings } label: {
            Group {
                if let url = auth.profileImageURL {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: "person.crop.circle")
                            .resizable()
                            .foregroundStyle(Color.ink2)
                    }
                    .frame(width: 34, height: 34)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.crop.circle")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                        .foregroundStyle(Color.themeInk)
                }
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Settings")
    }

    // MARK: Actions

    private func refresh() {
        stats = DashboardStats.load(context: modelContext)
        newQuota = StudyPlanner.remainingNewQuota(context: modelContext)
    }

    private func startup() async {
        LegacyMigration.run(context: modelContext)
        refresh()
        WidgetPublisher.publish(context: modelContext)
        await SigningStatus.scheduleExpiryReminders()
        await cloudSync()
    }

    private func cloudSync() async {
        guard auth.isLoggedIn else { return }
        await auth.pullKeys()
        await FirebaseService.shared.pullAndMerge(context: modelContext, uid: auth.uid, idToken: auth.idToken)
        LegacyMigration.run(context: modelContext)
        await FirebaseService.shared.syncChanged(context: modelContext)
        refresh()
        WidgetPublisher.publish(context: modelContext)
    }

    private func afterSheet() {
        refresh()
        WidgetPublisher.publish(context: modelContext)
        Task { await FirebaseService.shared.syncChanged(context: modelContext) }
    }

    /// kalima://word/<uuid> (from the widget) or kalima://review
    private func handle(_ url: URL) {
        guard url.scheme == "kalima" else { return }
        switch url.host {
        case "word":
            if let id = UUID(uuidString: url.lastPathComponent),
               let word = allWords.first(where: { $0.id == id }) {
                sheet = nil
                path = NavigationPath()
                path.append(word)
            }
        case "review":
            sheet = .review(extraNew: 0)
        default:
            break
        }
    }
}

// MARK: - Sheets & filters

enum DashboardSheet: Identifiable {
    case review(extraNew: Int)
    case practice([Word])
    case addWord(String)
    case settings

    var id: String {
        switch self {
        case .review(let n): return "review-\(n)"
        case .practice: return "practice"
        case .addWord(let q): return "add-\(q)"
        case .settings: return "settings"
        }
    }
}

enum WordFilter: String, CaseIterable, Identifiable {
    case all = "All", hard = "Hard", due = "Due", new = "New", learning = "Learning", mastered = "Mastered",
         leech = "Stuck", noun = "Noun", verb = "Verb", adjective = "Adjective", adverb = "Adverb"

    var id: String { rawValue }

    func matches(_ word: Word) -> Bool {
        let status = word.srsData.cardStatus
        switch self {
        case .all: return true
        case .hard: return word.isHard
        case .due:
            if case .review = status { return SRSEngine.isDue(word.srsData) }
            return false
        case .new: return word.srsData.isNew
        case .learning:
            switch status { case .learning, .relearning: return true; default: return false }
        case .mastered: return (word.srsData.stability ?? 0) >= 21
        case .leech: return word.tags.contains("leech")
        case .noun, .verb, .adjective, .adverb:
            return word.partOfSpeech.localizedCaseInsensitiveContains(rawValue)
        }
    }
}

/// Shared word actions (delete is used from the list and the detail page).
enum WordActions {
    static func delete(_ word: Word, context: ModelContext) {
        let wordID = word.id
        let auth = AuthManager.shared
        context.delete(word)
        do {
            try context.save()
            if auth.isLoggedIn {
                Task { try? await FirebaseService.shared.deleteWord(wordID: wordID, uid: auth.uid, idToken: auth.idToken) }
            }
            WidgetPublisher.publish(context: context)
        } catch {
            print("Failed to delete word: \(error.localizedDescription)")
        }
    }
}
