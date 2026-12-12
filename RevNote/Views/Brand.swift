import SwiftUI
import UIKit

/// RevNote's logo: the "RevNote" wordmark ("Rev" heavy, "Note" regular in the accent color) whose "o"
/// is the needle-check gauge from the app icon. One renderer draws it for the app and the PDFs,
/// so they always match.
enum RevNoteLogo {
    struct Colors {
        var rev: UIColor      // "Rev" and the gauge's checkmark needle
        var note: UIColor     // "N", "te" and the gauge ring
    }

    private static func parts(_ size: CGFloat, _ c: Colors) -> (lead: NSAttributedString, tail: NSAttributedString, regular: UIFont) {
        let heavy = UIFont.systemFont(ofSize: size, weight: .heavy)
        let regular = UIFont.systemFont(ofSize: size, weight: .regular)
        let lead = NSMutableAttributedString(string: "Rev", attributes: [.font: heavy, .foregroundColor: c.rev])
        lead.append(NSAttributedString(string: "N", attributes: [.font: regular, .foregroundColor: c.note]))
        let tail = NSAttributedString(string: "te", attributes: [.font: regular, .foregroundColor: c.note])
        return (lead, tail, regular)
    }

    /// The gauge is a little larger than a lowercase "o" and sits on the baseline.
    private static func gauge(_ size: CGFloat, _ font: UIFont) -> (diameter: CGFloat, gap: CGFloat) {
        (font.xHeight * 1.32, size * 0.04)
    }

    static func size(fontSize: CGFloat) -> CGSize {
        let p = parts(fontSize, Colors(rev: .black, note: .black))
        let g = gauge(fontSize, p.regular)
        return CGSize(width: ceil(p.lead.size().width + g.gap * 2 + g.diameter + p.tail.size().width),
                      height: ceil(p.regular.lineHeight))
    }

    /// Draws the logo with its top-left corner at `origin`. Returns the size used.
    @discardableResult
    static func draw(at origin: CGPoint, fontSize: CGFloat, colors: Colors, in cg: CGContext) -> CGSize {
        let p = parts(fontSize, colors)
        let g = gauge(fontSize, p.regular)
        p.lead.draw(at: origin)
        let baseline = origin.y + p.regular.ascender
        let d = g.diameter
        let rect = CGRect(x: origin.x + p.lead.size().width + g.gap, y: baseline - d * 0.98, width: d, height: d)
        let lw = max(fontSize * 0.095, 0.9)
        let r = (d - lw) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)

        cg.saveGState()
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        // Ring: a gauge dial, open at the bottom (270° sweep).
        cg.setStrokeColor(colors.note.cgColor)
        cg.setLineWidth(lw)
        cg.addArc(center: c, radius: r, startAngle: .pi * 0.75, endAngle: .pi * 2.25, clockwise: false)
        cg.strokePath()
        // Tick marks once there's room for them.
        if fontSize >= 30 {
            cg.setLineWidth(lw * 0.4)
            for i in 0...4 {
                let a = CGFloat.pi * 0.75 + CGFloat(i) * (CGFloat.pi * 1.5 / 4)
                let outer = r - lw * 0.95, inner = r - lw * 1.65
                cg.move(to: CGPoint(x: c.x + cos(a) * inner, y: c.y + sin(a) * inner))
                cg.addLine(to: CGPoint(x: c.x + cos(a) * outer, y: c.y + sin(a) * outer))
            }
            cg.strokePath()
        }
        // Needle: a checkmark sweeping up to the right.
        cg.setStrokeColor(colors.rev.cgColor)
        cg.setLineWidth(lw * 1.05)
        cg.move(to: CGPoint(x: c.x - r * 0.42, y: c.y + r * 0.08))
        cg.addLine(to: CGPoint(x: c.x - r * 0.08, y: c.y + r * 0.42))
        cg.addLine(to: CGPoint(x: c.x + r * 0.50, y: c.y - r * 0.40))
        cg.strokePath()
        cg.restoreGState()

        p.tail.draw(at: CGPoint(x: rect.maxX + g.gap, y: origin.y))
        return size(fontSize: fontSize)
    }

    static func image(fontSize: CGFloat, colors: Colors) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        return UIGraphicsImageRenderer(size: size(fontSize: fontSize), format: format).image { ctx in
            draw(at: .zero, fontSize: fontSize, colors: colors, in: ctx.cgContext)
        }
    }
}

/// The logo as a SwiftUI view. Follows the chosen color scheme and light/dark mode.
struct RevNoteWordmark: View {
    var size: CGFloat = 22
    /// Use on the always-dark cluster or PDF band.
    var onDark = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = onDark || scheme == .dark
        let palette = PaletteStore.shared.current
        Image(uiImage: RevNoteLogo.image(fontSize: size, colors: .init(rev: dark ? .white : .black,
                                                                      note: dark ? palette.accent : palette.accentLight)))
            .accessibilityLabel("RevNote")
    }
}

#Preview {
    VStack(spacing: 20) {
        RevNoteWordmark()
        RevNoteWordmark(size: 34)
    }
    .padding()
}
