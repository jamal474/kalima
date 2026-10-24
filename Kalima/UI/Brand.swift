import SwiftUI
import UIKit
import CoreText

// ─────────────────────────────────────────────────────────────────────────────
// kalima brand: the mark ("k." — a word, defined), the wordmark ("kalima."),
// colours and type. See docs/BRAND.md.
// ─────────────────────────────────────────────────────────────────────────────

extension Color {
    /// Slate blue — fills: the icon, primary buttons, selected chips.
    static let theme = Color(red: 0.384, green: 0.564, blue: 0.764)              // #6290C3

    /// Ink blue — text, links and tints on plain backgrounds (≥ 4.5:1 in both modes).
    static let themeInk = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.553, green: 0.706, blue: 0.886, alpha: 1)           // #8DB4E2
            : UIColor(red: 0.243, green: 0.424, blue: 0.639, alpha: 1)           // #3E6CA3
    })

    /// The orange full stop from the logo. Use sparingly: the mark, the
    /// wordmark, and the end of a few headlines ("All caught up.").
    static let stop = Color(red: 1.0, green: 0.624, blue: 0.263)                 // #FF9F43

    /// Off-white of the letter on the icon.
    static let paper = Color(red: 0.984, green: 0.973, blue: 0.949)              // #FBF8F2
}

/// DM Serif Display — the face of the icon and wordmark (SIL Open Font
/// License, bundled under Resources/Fonts). Everything else uses the system
/// serif (New York) so it scales with Dynamic Type.
enum BrandFont {
    static let name = "DMSerifDisplay-Regular"

    /// Registers the bundled font for this process (no Info.plist entry needed).
    static func register() {
        guard UIFont(name: name, size: 12) == nil,
              let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    static func font(_ size: CGFloat) -> Font {
        UIFont(name: name, size: size) != nil
            ? .custom(name, size: size)
            : .system(size: size, weight: .bold, design: .serif)
    }
}

/// Serif navigation titles everywhere, matching the wordmark.
enum BrandAppearance {
    static func apply() {
        let bar = UINavigationBar.appearance()
        if let large = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle)
            .withDesign(.serif)?.withSymbolicTraits(.traitBold) {
            bar.largeTitleTextAttributes = [.font: UIFont(descriptor: large, size: 0)]
        }
        if let inline = UIFontDescriptor.preferredFontDescriptor(withTextStyle: .headline)
            .withDesign(.serif) {
            bar.titleTextAttributes = [.font: UIFont(descriptor: inline, size: 0)]
        }
    }
}

// MARK: - Mark & wordmark

/// The app icon drawn in SwiftUI: "k." on slate blue.
struct BrandMark: View {
    var size: CGFloat = 96

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
            .fill(Color.theme)
            .frame(width: size, height: size)
            .overlay {
                Text("k\(Text(".").foregroundStyle(Color.stop))")
                    .font(BrandFont.font(size * 0.625))
                    .foregroundStyle(Color.paper)
                    .fixedSize()
                    // Same optical nudge as the exported icon.
                    .offset(x: size * 0.0137, y: size * 0.0016)
            }
            .accessibilityHidden(true)
    }
}

/// "kalima." in DM Serif Display with the orange full stop.
struct Wordmark: View {
    var size: CGFloat = 34
    var color: Color = .primary

    var body: some View {
        Text("kalima\(Text(".").foregroundStyle(Color.stop))")
            .font(BrandFont.font(size))
            .foregroundStyle(color)
            .accessibilityLabel("kalima")
    }
}

/// A serif headline ending in the orange full stop: "All caught up."
struct StopHeadline: View {
    let text: String
    var font: Font = .system(.title2, design: .serif).weight(.bold)

    var body: some View {
        Text("\(text)\(Text(".").foregroundStyle(Color.stop))")
            .font(font)
    }
}

extension View {
    /// Card and section titles: system serif, semibold.
    func brandHeading(_ style: Font.TextStyle = .headline) -> some View {
        font(.system(style, design: .serif).weight(.semibold))
    }
}
