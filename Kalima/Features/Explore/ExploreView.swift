import SwiftUI
import SwiftData

/// Learn words in families:
/// • Roots — words sharing a Latin/Greek root (bene: benevolent, benefactor…)
/// • Meaning groups — GRE synonym sets (praise: laud, extol, eulogy…), which is
///   exactly what Sentence Equivalence questions test.
struct ExploreView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case roots = "Roots", groups = "Meaning groups"
        var id: String { rawValue }
    }

    @Query(sort: \Word.term) private var words: [Word]
    @State private var tab: Tab = .roots
    @State private var search = ""
    @State private var addRequest: AddWordRequest?

    // MARK: Families

    struct Family: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let words: [Word]
        let suggestions: [String]
        /// Orange for roots, teal for meaning groups.
        let tone: Tone
    }

    private var collectionTerms: Set<String> { Set(words.map { $0.term.lowercased() }) }

    private var rootFamilies: [Family] {
        var byKey: [String: (part: RootPart, words: [Word], suggestions: [String])] = [:]
        for word in words {
            for root in word.roots ?? [] where root.kind != "suffix" {
                let key = root.familyKey
                guard !key.isEmpty else { continue }
                var entry = byKey[key] ?? (part: root, words: [], suggestions: [])
                if !entry.words.contains(where: { $0.id == word.id }) { entry.words.append(word) }
                entry.suggestions += word.rootFamily ?? []
                byKey[key] = entry
            }
        }
        return byKey.map { key, value in
            let subtitle = [value.part.meaning, value.part.origin].compactMap { $0 }.filter { !$0.isEmpty }
                .joined(separator: " · ")
            let suggestions = orderedUnique(value.suggestions).filter { !collectionTerms.contains($0.lowercased()) }
            return Family(id: "root-\(key)",
                          title: value.part.kind == "prefix" ? "\(value.part.part)-" : value.part.part,
                          subtitle: subtitle, words: value.words, suggestions: Array(suggestions.prefix(6)),
                          tone: .orange)
        }
        .sorted { ($0.words.count, $1.title) > ($1.words.count, $0.title) }
    }

    private var meaningGroups: [Family] {
        Dictionary(grouping: words.filter { $0.meaningGroup != nil }, by: { $0.meaningGroup! })
            .map { group, members in
                let synonyms = orderedUnique(members.flatMap(\.synonyms))
                    .filter { !collectionTerms.contains($0.lowercased()) }
                return Family(id: "group-\(group)", title: group.capitalized,
                              subtitle: "\(members.count) word\(members.count == 1 ? "" : "s")",
                              words: members.sorted { $0.term < $1.term },
                              suggestions: Array(synonyms.prefix(6)),
                              tone: .teal)
            }
            .sorted { ($0.words.count, $1.title) > ($1.words.count, $0.title) }
    }

    private var shown: [Family] {
        let all = tab == .roots ? rootFamilies : meaningGroups
        guard !search.isEmpty else { return all }
        return all.filter { family in
            family.title.localizedCaseInsensitiveContains(search)
            || family.subtitle.localizedCaseInsensitiveContains(search)
            || family.words.contains { $0.term.localizedCaseInsensitiveContains(search) }
        }
    }

    // MARK: Body

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                Text(tab == .roots
                     ? "One root unlocks many words. Ticked words are in your list; tap a + word to add it."
                     : "GRE Sentence Equivalence asks for two words with the same meaning. Study each group together.")
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)

                if shown.isEmpty {
                    ContentUnavailableView(
                        tab == .roots ? "No roots yet" : "No groups yet",
                        systemImage: tab == .roots ? "leaf" : "square.stack.3d.up",
                        description: Text("Roots and groups appear once a word has its AI notes. Settings → Add roots & mnemonics fills in older words.")
                    )
                    .padding(.top, 30)
                }

                ForEach(shown) { family in
                    FamilyCard(family: family, onAdd: { addRequest = AddWordRequest(id: $0) })
                }
            }
            .padding(16)
        }
        .pageBackground()
        .navigationTitle("Explore")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: tab == .roots ? "Search roots" : "Search groups")
        .sheet(item: $addRequest) { request in
            AddWordView(initialQuery: request.id)
        }
    }
}

private struct FamilyCard: View {
    let family: ExploreView.Family
    let onAdd: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(family.title)
                    .font(.serif(.title3, weight: .bold))
                    .foregroundStyle(family.tone.ink)
                Text(family.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
                Spacer(minLength: 0)
            }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(family.words) { word in
                    NavigationLink(value: word) {
                        WordChip(word.term, kind: .inList)
                    }
                    .buttonStyle(.pressable)
                }
                ForEach(family.suggestions, id: \.self) { suggestion in
                    Button { onAdd(suggestion) } label: {
                        WordChip(suggestion, kind: .add)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Add \(suggestion)")
                }
            }
        }
        .cardSurface()
    }
}
