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
    @State private var addRequest: AddRequest?

    struct AddRequest: Identifiable { let id: String }

    // MARK: Families

    struct Family: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let words: [Word]
        let suggestions: [String]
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
                          subtitle: subtitle, words: value.words, suggestions: Array(suggestions.prefix(6)))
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
                              suggestions: Array(synonyms.prefix(6)))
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
                     ? "One root unlocks many words. Green words are in your list; tap a grey one to add it."
                     : "GRE Sentence Equivalence asks for two words with the same meaning. Study each group together.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if shown.isEmpty {
                    ContentUnavailableView(
                        tab == .roots ? "No roots yet" : "No groups yet",
                        systemImage: tab == .roots ? "leaf" : "square.stack.3d.up",
                        description: Text("Roots and groups appear after words are enriched. Settings → “Add roots & mnemonics” fills in older words.")
                    )
                    .padding(.top, 30)
                }

                ForEach(shown) { family in
                    FamilyCard(family: family, onAdd: { addRequest = AddRequest(id: $0) })
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(family.title)
                    .font(.title3.bold())
                    .foregroundStyle(.orange)
                Text(family.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            FlowLayout {
                ForEach(family.words) { word in
                    NavigationLink(value: word) {
                        Chip(text: word.term, color: .green, systemImage: word.isHard ? "flame.fill" : nil)
                    }
                    .buttonStyle(.plain)
                }
                ForEach(family.suggestions, id: \.self) { suggestion in
                    Button { onAdd(suggestion) } label: {
                        Chip(text: suggestion, color: .gray, systemImage: "plus")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
