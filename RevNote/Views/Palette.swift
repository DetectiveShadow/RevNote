import SwiftUI
import Observation

/// A RevNote color scheme. Each one follows the "dark cockpit" idea used in modern car
/// displays: a neutral base, depth from slightly lighter surfaces, and ONE accent color.
/// Amber and red are kept for cautions and warnings in every scheme.
struct Palette: Identifiable, Equatable {
    let id: String
    let name: String
    let blurb: String
    // Dark-mode surfaces
    let bg: UIColor
    let card: UIColor
    let cardRaised: UIColor
    /// The instrument cluster, always dark.
    let cluster: UIColor
    /// Accent on dark surfaces, and a deeper version for light mode.
    let accent: UIColor
    let accentLight: UIColor
    /// Second gauge: a quieter companion to the accent.
    let gauge2: UIColor

    static func == (a: Palette, b: Palette) -> Bool { a.id == b.id }

    static let graphite = Palette(
        id: "graphite", name: "Graphite & Ice",
        blurb: "Neutral graphite with one ice-blue accent. Calm and premium, like an eco or comfort mode.",
        bg: .hex(0x0B0D10), card: .hex(0x15181D), cardRaised: .hex(0x1E2228), cluster: .hex(0x06080A),
        accent: .hex(0x5AB8FF), accentLight: .hex(0x0A6FD6), gauge2: .hex(0xB8DDFF))

    static let electric = Palette(
        id: "electric", name: "Electric",
        blurb: "Deep navy with a cyan accent and a violet second gauge. The modern EV look.",
        bg: .hex(0x060A13), card: .hex(0x0E1525), cardRaised: .hex(0x162036), cluster: .hex(0x04070F),
        accent: .hex(0x22D3EE), accentLight: .hex(0x0B8EA6), gauge2: .hex(0x8E7CFF))

    static let sport = Palette(
        id: "sport", name: "Sport",
        blurb: "Carbon black with a crimson accent and white needles, like a sport mode.",
        bg: .hex(0x0A0A0B), card: .hex(0x161617), cardRaised: .hex(0x212123), cluster: .hex(0x050505),
        accent: .hex(0xFF3B5C), accentLight: .hex(0xD0183A), gauge2: .hex(0xEDEDED))

    static let heritage = Palette(
        id: "heritage", name: "Heritage",
        blurb: "Warm black with copper and cream, like classic analog gauges.",
        bg: .hex(0x0F0D0B), card: .hex(0x1B1815), cardRaised: .hex(0x26211C), cluster: .hex(0x0A0908),
        accent: .hex(0xE39A5B), accentLight: .hex(0xA65A1C), gauge2: .hex(0xF1E4C8))

    static let emerald = Palette(
        id: "emerald", name: "Emerald",
        blurb: "The original RevNote green on cool charcoal.",
        bg: .hex(0x0B0E10), card: .hex(0x161A1D), cardRaised: .hex(0x1E2327), cluster: .hex(0x090B0D),
        accent: .hex(0x29CC87), accentLight: .hex(0x0F8A57), gauge2: .hex(0xA4F0CF))

    static let all: [Palette] = [graphite, electric, sport, heritage, emerald]
}

/// The chosen scheme. Views read it through `Theme`, and SwiftUI's Observation
/// tracks those reads, so changing the scheme redraws everything at once.
@Observable
final class PaletteStore {
    static let shared = PaletteStore()
    var current: Palette {
        didSet { UserDefaults.standard.set(current.id, forKey: "palette") }
    }
    private init() {
        let saved = UserDefaults.standard.string(forKey: "palette")
        current = Palette.all.first { $0.id == saved } ?? .graphite
    }
}

extension UIColor {
    static func hex(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}

/// Settings row: a swatch strip for one scheme.
struct PaletteSwatch: View {
    let palette: Palette
    var body: some View {
        HStack(spacing: 0) {
            Color(palette.cluster)
            Color(palette.card)
            Color(palette.accent)
            Color(palette.gauge2)
        }
        .frame(width: 64, height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.15)))
    }
}
