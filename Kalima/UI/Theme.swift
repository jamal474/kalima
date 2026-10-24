import SwiftUI
import UIKit

// ─────────────────────────────────────────────────────────────────────────────
// Design tokens: surfaces, text, tones, corner sizes, fonts and button styles.
// Screens use these instead of system colours so everything matches.
// Brand colours (theme, themeInk, stop, paper) live in Brand.swift.
// Guide: docs/BRAND.md
// ─────────────────────────────────────────────────────────────────────────────

extension UIColor {
    /// 0xRRGGBB
    nonisolated convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: 1)
    }
}

extension Color {
    /// A colour with separate light- and dark-mode values (0xRRGGBB).
    nonisolated static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light)
        })
    }

    // MARK: Surfaces

    /// Every screen's background: warm paper.
    static let page     = adaptive(0xF5F2EB, 0x0F1012)
    /// Cards, lists and the review card.
    static let card     = adaptive(0xFFFFFF, 0x1C1D20)
    /// Tiles, fields and chips inside a card.
    static let sunken   = adaptive(0xF1EDE5, 0x26272B)
    /// Fields and round buttons that sit directly on the page.
    static let field    = adaptive(0xECE7DE, 0x1E1F22)
    /// Card borders and dividers. Cards use this instead of shadows.
    static let hairline = adaptive(0xE6E0D4, 0x2E3035)

    // MARK: Text

    /// Main text.
    static let ink  = adaptive(0x1C1B19, 0xF2F0EB)
    /// Secondary text. ≥ 4.6:1 on every surface and tone fill.
    static let ink2 = adaptive(0x6B665D, 0xA39E95)
}

/// A colour pair: a light fill, and a darker ink for text and icons on that
/// fill or on a card. Every pair is ≥ 5.4:1 in light and dark mode.
struct Tone {
    let fill: Color
    let ink: Color

    /// New words, part of speech, secondary buttons.
    static let blue   = Tone(fill: .adaptive(0xE7EEF7, 0x1E2A3A), ink: .adaptive(0x345E91, 0x9CC0EA))
    /// Learning, roots.
    static let orange = Tone(fill: .adaptive(0xFBEAD8, 0x3A2716), ink: .adaptive(0x97470A, 0xF2B27A))
    /// Review, Good, success, already in your list.
    static let green  = Tone(fill: .adaptive(0xE1F1E5, 0x17301F), ink: .adaptive(0x1F6B36, 0x86D19A))
    /// Again, forgotten, hard words, delete.
    static let red    = Tone(fill: .adaptive(0xFAE3E1, 0x3C1C1A), ink: .adaptive(0xAE2A20, 0xF49A92))
    /// Mnemonics only.
    static let purple = Tone(fill: .adaptive(0xEEE7F8, 0x2C2240), ink: .adaptive(0x6A3EA6, 0xC6A9F0))
    /// Meaning groups only.
    static let teal   = Tone(fill: .adaptive(0xDDEFEF, 0x123232), ink: .adaptive(0x0F6264, 0x7FD3D3))
    /// Grey: user tags, practice mode.
    static let neutral = Tone(fill: .sunken, ink: .ink2)
}

/// Three corner sizes. Nothing else.
enum Radius {
    /// Cards and lists.
    static let card: CGFloat = 20
    /// The review card.
    static let reviewCard: CGFloat = 24
    /// Buttons, fields, tiles and panels inside a card.
    static let block: CGFloat = 14
    // Tags and chips are capsules.
}

extension Font {
    /// New York at a text style. Words are always set in serif.
    static func serif(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}

// MARK: - Surfaces

/// White card with a hairline border: the container for every section.
struct CardSurface: ViewModifier {
    var padding: CGFloat
    var radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: shape)
            .overlay(shape.strokeBorder(Color.hairline, lineWidth: 1))
    }
}

extension View {
    /// White card with a hairline border.
    func cardSurface(padding: CGFloat = 16, radius: CGFloat = Radius.card) -> some View {
        modifier(CardSurface(padding: padding, radius: radius))
    }

    /// Warm paper behind a whole screen.
    func pageBackground() -> some View {
        background(Color.page.ignoresSafeArea())
    }

    /// The tinted panel that marks the mnemonic shown on the review card.
    func mnemonicPanel() -> some View {
        padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tone.purple.fill, in: RoundedRectangle(cornerRadius: Radius.block, style: .continuous))
    }
}

// MARK: - Buttons
// Four kinds: primary (one per screen), secondary (tinted), quiet (text only),
// and round icon buttons (PronounceButton, the add button).

/// The main action on a screen: Start review, Reveal, Save word, Done.
/// Theme fill with black text (6.3:1), 54 tall.
struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
        return configuration.label
            .font(.headline)
            .foregroundStyle(isEnabled ? Color.black : Color.ink2)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(isEnabled ? Color.theme : Color.sunken, in: shape)
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Tinted button: Add 10 GRE words, New ones, Learn 5 more. 44 tall.
struct SecondaryActionStyle: ButtonStyle {
    var tone: Tone = .blue
    var fullWidth: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
        return configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tone.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: fullWidth ? CGFloat.infinity : nil, minHeight: 44)
            .background(tone.fill, in: shape)
            .contentShape(shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.5)
    }
}

/// Text-only action: Practice, Reset progress, Delete word.
struct QuietActionStyle: ButtonStyle {
    var color: Color = .themeInk

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// No chrome, just a fade while pressed. For buttons that draw their own background.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == PrimaryActionStyle {
    static var primaryAction: PrimaryActionStyle { PrimaryActionStyle() }
}

extension ButtonStyle where Self == SecondaryActionStyle {
    static var secondaryAction: SecondaryActionStyle { SecondaryActionStyle() }
    static func secondaryAction(_ tone: Tone, fullWidth: Bool = false) -> SecondaryActionStyle {
        SecondaryActionStyle(tone: tone, fullWidth: fullWidth)
    }
}

extension ButtonStyle where Self == QuietActionStyle {
    static var quietAction: QuietActionStyle { QuietActionStyle() }
    static func quietAction(_ color: Color) -> QuietActionStyle { QuietActionStyle(color: color) }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}
