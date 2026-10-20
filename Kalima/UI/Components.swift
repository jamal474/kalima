import SwiftUI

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

// MARK: - Chips

struct Chip: View {
    let text: String
    var color: Color = .theme
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2)
            }
            Text(text)
                .font(.subheadline)
                .lineLimit(2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.12))
        .foregroundStyle(color == .theme ? Color.primary : color)
        .clipShape(Capsule())
    }
}

struct ChipCloud: View {
    let items: [String]
    var color: Color = .theme

    var body: some View {
        FlowLayout {
            ForEach(items, id: \.self) { Chip(text: $0, color: color) }
        }
    }
}

// MARK: - Roots

/// "ob  +  strep  +  -ous" with each part's meaning underneath.
struct RootBreakdownView: View {
    let roots: [RootPart]
    var compact: Bool = false

    var body: some View {
        FlowLayout(spacing: 6, lineSpacing: 8) {
            ForEach(Array(roots.enumerated()), id: \.offset) { index, root in
                HStack(spacing: 6) {
                    if index > 0 {
                        Text("+").font(.subheadline.bold()).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(root.part)
                            .font(compact ? Font.subheadline.bold() : Font.headline)
                            .foregroundStyle(kindColor(root.kind))
                        Text(root.meaning)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(kindColor(root.kind).opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    private func kindColor(_ kind: String) -> Color {
        switch kind {
        case "prefix": return .indigo
        case "suffix": return .teal
        default:       return .orange
        }
    }
}

/// Roots + origin story + family, used on the word page and the add sheet.
struct RootsSection: View {
    let roots: [RootPart]
    let etymology: String?
    let family: [String]
    var familyInCollection: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !roots.isEmpty {
                RootBreakdownView(roots: roots)
            }
            if let etymology, !etymology.isEmpty {
                Text(etymology)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let origin = roots.compactMap(\.origin).first {
                Label(origin, systemImage: "globe")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !family.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Same root")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    FlowLayout {
                        ForEach(family, id: \.self) { w in
                            Chip(text: w,
                                 color: familyInCollection.contains(w.lowercased()) ? .green : .theme,
                                 systemImage: familyInCollection.contains(w.lowercased()) ? "checkmark" : nil)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Mnemonics

struct MnemonicRow: View {
    let item: MnemonicItem
    var isPinned: Bool = false
    var onPin: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if let type = item.type, !type.isEmpty {
                    Text(type.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.purple)
                }
                Text(item.mnemonic)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !item.explanation.isEmpty {
                    Text(item.explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let onPin {
                Button(action: onPin) {
                    Image(systemName: isPinned ? "star.fill" : "star")
                        .foregroundStyle(isPinned ? Color.yellow : Color.secondary)
                        .font(.body)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPinned ? "Shown on review card" : "Show this on the review card")
            }
        }
    }
}

// MARK: - Cards

struct SectionCard<Content: View>: View {
    let title: String?
    var systemImage: String? = nil
    var tint: Color = .secondary
    let content: Content

    init(_ title: String? = nil, systemImage: String? = nil, tint: Color = .secondary,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack(spacing: 6) {
                    if let systemImage { Image(systemName: systemImage) }
                    Text(title)
                }
                .font(.caption.bold())
                .textCase(.uppercase)
                .foregroundStyle(tint)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct POSBadge: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.caption.bold())
            .foregroundColor(.theme)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.theme.opacity(0.1))
            .cornerRadius(6)
    }
}
