import SwiftUI

// RevNote's visual language: dark-first, instrument-panel inspired, one green accent,
// and a consistent color per entry type and category.

enum Theme {
    private static var p: Palette { PaletteStore.shared.current }
    private static func dyn(_ dark: UIColor, _ light: UIColor) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    static var bg: Color { dyn(p.bg, .systemGroupedBackground) }
    static var card: Color { dyn(p.card, .secondarySystemGroupedBackground) }
    static var cardRaised: Color { dyn(p.cardRaised, .tertiarySystemGroupedBackground) }
    static let stroke = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 1, alpha: 0.07) : UIColor(white: 0, alpha: 0.06) })
    /// The instrument cluster is always dark, like a real one.
    static var cluster: Color { Color(p.cluster) }
    /// The scheme's single accent color.
    static var accent: Color { dyn(p.accent, p.accentLight) }
    /// The second cluster gauge, a quieter companion to the accent.
    static var gauge2: Color { Color(p.gauge2) }
    static let paper = Color(red: 0.965, green: 0.957, blue: 0.937)

    static let service = Color(red: 0.31, green: 0.55, blue: 1.0)
    static let fuel = Color(red: 1.0, green: 0.62, blue: 0.04)
    static let expense = Color(red: 0.75, green: 0.35, blue: 0.95)
    static let ok = Color(red: 0.16, green: 0.80, blue: 0.53)
    static let warn = Color(red: 1.0, green: 0.70, blue: 0.0)
    static let alert = Color(red: 1.0, green: 0.27, blue: 0.23)
}

extension EntryKind {
    var color: Color {
        switch self {
        case .service: Theme.service
        case .fuel: Theme.fuel
        case .expense: Theme.expense
        }
    }
}

extension ServiceCategory {
    var color: Color {
        switch self {
        case .oilChange: Color(red: 0.96, green: 0.62, blue: 0.20)
        case .tires: Color(red: 0.20, green: 0.78, blue: 0.75)
        case .alignment: Color(red: 0.25, green: 0.70, blue: 0.85)
        case .brakes: Color(red: 0.95, green: 0.33, blue: 0.33)
        case .brakeFluid: Color(red: 0.90, green: 0.45, blue: 0.40)
        case .battery: Color(red: 0.35, green: 0.82, blue: 0.40)
        case .inspection: Color(red: 0.40, green: 0.70, blue: 1.0)
        case .fluids: Color(red: 0.30, green: 0.60, blue: 0.95)
        case .coolant: Color(red: 0.25, green: 0.80, blue: 0.95)
        case .transmissionFluid: Color(red: 0.85, green: 0.35, blue: 0.45)
        case .frontDifferential: Color(red: 0.80, green: 0.60, blue: 0.30)
        case .rearDifferential: Color(red: 0.72, green: 0.52, blue: 0.26)
        case .transferCase: Color(red: 0.62, green: 0.70, blue: 0.35)
        case .filters: Color(red: 0.55, green: 0.55, blue: 0.95)
        case .sparkPlugs: Color(red: 0.98, green: 0.75, blue: 0.20)
        case .serpentineBelt: Color(red: 0.55, green: 0.65, blue: 0.75)
        case .uJoints: Color(red: 0.85, green: 0.65, blue: 0.35)
        case .wipers: Color(red: 0.98, green: 0.82, blue: 0.25)
        case .repair: Color(red: 0.98, green: 0.50, blue: 0.30)
        case .detailing: Color(red: 0.95, green: 0.45, blue: 0.70)
        case .modification: Color(red: 0.70, green: 0.45, blue: 0.95)
        case .other: Color(red: 0.60, green: 0.64, blue: 0.68)
        }
    }
}

extension ExpenseCategory {
    var color: Color {
        switch self {
        case .insurance: Color(red: 0.55, green: 0.45, blue: 0.98)
        case .registration: Color(red: 0.40, green: 0.65, blue: 0.95)
        case .parking: Color(red: 0.30, green: 0.75, blue: 0.85)
        case .tolls: Color(red: 0.95, green: 0.70, blue: 0.25)
        case .wash: Color(red: 0.35, green: 0.80, blue: 0.95)
        case .detailing: Color(red: 0.95, green: 0.45, blue: 0.70)
        case .cleaning: Color(red: 0.55, green: 0.85, blue: 0.75)
        case .storage: Color(red: 0.65, green: 0.60, blue: 0.50)
        case .loan, .lease: Color(red: 0.35, green: 0.78, blue: 0.55)
        case .fines: Color(red: 0.95, green: 0.35, blue: 0.40)
        case .accessories: Color(red: 0.90, green: 0.50, blue: 0.80)
        case .other: Color(red: 0.75, green: 0.45, blue: 0.95)
        }
    }
}

extension LogEntry {
    /// Category color for services and expenses, type color for fuel.
    var tint: Color {
        switch kind {
        case .fuel: return Theme.fuel
        case .service: return ServiceCategory.allCases.first { $0.label == category }?.color ?? Theme.service
        case .expense: return ExpenseCategory.allCases.first { $0.label == category }?.color ?? Theme.expense
        }
    }
}

/// Category color by display name (used by charts and reports).
func categoryColor(named name: String) -> Color {
    if name == "Fuel" { return Theme.fuel }
    if let s = ServiceCategory.allCases.first(where: { $0.label == name }) { return s.color }
    if let e = ExpenseCategory.allCases.first(where: { $0.label == name }) { return e.color }
    return .gray
}

// MARK: - Surfaces

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.stroke))
    }
}

extension View {
    func rnCard(padding: CGFloat = 16, radius: CGFloat = 20) -> some View {
        modifier(CardBackground(padding: padding, radius: radius))
    }
}

/// Small grey label over a value, like the captions on a gauge.
struct Caption: View {
    let text: String
    var symbol: String?
    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }
}

// MARK: - Numbers

/// Large money amount with smaller, dimmer cents: "$15,712" + ".56".
struct MoneyText: View {
    let amount: Double
    var currency: String = "USD"
    var size: CGFloat = 34
    var body: some View {
        let s = Fmt.money(amount, currency)
        let sep = Locale.current.decimalSeparator ?? "."
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if let r = s.range(of: sep, options: .backwards) {
                Text(s[..<r.lowerBound]).font(.system(size: size, weight: .bold, design: .rounded))
                Text(s[r.lowerBound...]).font(.system(size: size * 0.55, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            } else {
                Text(s).font(.system(size: size, weight: .bold, design: .rounded))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// A number with a smaller unit after it: "22,820" + " mi".
struct ValueUnit: View {
    let value: String
    let unit: String
    var size: CGFloat = 28
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
            Text(unit).font(.system(size: size * 0.5, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// Up/down change badge, e.g. "↑ 12% vs 2025". Spending going up is shown in red.
struct ChangeBadge: View {
    let current: Double
    let previous: Double
    let label: String
    var body: some View {
        if previous > 0 {
            let change = (current - previous) / previous
            let up = change >= 0
            HStack(spacing: 3) {
                Image(systemName: up ? "arrow.up.right" : "arrow.down.right")
                Text("\(Int(abs(change * 100).rounded()))% \(label)")
            }
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(up ? Theme.alert : Theme.ok)
            .background((up ? Theme.alert : Theme.ok).opacity(0.15), in: Capsule())
        }
    }
}

/// Small rounded chip with an optional icon, used for entry details.
struct Chip: View {
    let text: String
    var symbol: String?
    var tint: Color = .secondary
    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .semibold)) }
            Text(text)
        }
        .font(.caption2.weight(.medium).monospacedDigit())
        .padding(.horizontal, 7).padding(.vertical, 3)
        .foregroundStyle(tint)
        .background(tint.opacity(0.13), in: Capsule())
    }
}

/// Horizontal bar of shares, e.g. service / fuel / expense.
struct ShareBar: View {
    let parts: [(value: Double, color: Color)]
    var height: CGFloat = 6
    var body: some View {
        let total = parts.reduce(0) { $0 + $1.value }
        GeometryReader { geo in
            HStack(spacing: 3) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    if p.value > 0 {
                        Capsule().fill(p.color)
                            .frame(width: max(4, (geo.size.width - CGFloat(parts.count - 1) * 3) * p.value / max(total, 0.01)))
                    }
                }
            }
        }
        .frame(height: height)
    }
}

/// "Life left" bar: full when just serviced, empty when due.
struct LifeBar: View {
    let remaining: Double
    var tint: Color
    var height: CGFloat = 5
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18))
                Capsule().fill(tint).frame(width: max(height, geo.size.width * min(max(remaining, 0), 1)))
            }
        }
        .frame(height: height)
    }
}

extension MaintenanceSchedule {
    var lifeLeft: Double { 1 - progress }
    var statusColor: Color {
        switch status {
        case .overdue: Theme.alert
        case .dueSoon: Theme.warn
        case .ok: Theme.ok
        }
    }
    /// "2,335 mi left · ~Feb 15" style summary.
    var remainingText: String {
        var parts: [String] = []
        if let o = nextOdometer, let v = vehicle {
            let left = o - v.odometer
            parts.append(left >= 0 ? "\(Fmt.distance(left, v.distanceUnit)) left" : "\(Fmt.distance(-left, v.distanceUnit)) over")
        }
        if let d = nextDate {
            parts.append(d < .now ? "due \(Fmt.date(d))" : "~\(d.formatted(.dateTime.month(.abbreviated).day().year()))")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Gauges

/// Instrument-style gauge: 240° sweep, tick marks, glowing value arc and a needle.
struct ClusterGauge: View {
    let fraction: Double
    let value: String
    let unit: String
    let title: String
    var tint: Color = Theme.accent
    var ticks = 30

    private let start = 150.0
    private let sweep = 240.0

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let r = side / 2
            let f = min(max(fraction, 0), 1)
            ZStack {
                Circle().fill(RadialGradient(colors: [tint.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: r))
                Circle().trim(from: 0, to: sweep / 360)
                    .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: side * 0.06, lineCap: .round))
                    .rotationEffect(.degrees(start))
                    .padding(side * 0.03)
                Circle().trim(from: 0, to: f * sweep / 360)
                    .stroke(AngularGradient(colors: [tint.opacity(0.35), tint], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(max(f * sweep, 1))),
                            style: StrokeStyle(lineWidth: side * 0.06, lineCap: .round))
                    .rotationEffect(.degrees(start))
                    .padding(side * 0.03)
                    .shadow(color: tint.opacity(0.7), radius: 5)
                ForEach(0...ticks, id: \.self) { i in
                    let major = i % 5 == 0
                    Capsule()
                        .fill(Color.white.opacity(major ? 0.6 : 0.22))
                        .frame(width: major ? 2 : 1, height: major ? side * 0.07 : side * 0.04)
                        .offset(y: -(r - side * 0.15))
                        .rotationEffect(.degrees(start + 90 + sweep * Double(i) / Double(ticks)))
                }
                Capsule()
                    .fill(LinearGradient(colors: [tint, .white], startPoint: .bottom, endPoint: .top))
                    .frame(width: 3, height: r * 0.58)
                    .offset(y: -r * 0.29)
                    .rotationEffect(.degrees(start + 90 + sweep * f))
                    .shadow(color: tint, radius: 4)
                Circle().fill(Theme.cluster).frame(width: side * 0.1).overlay(Circle().stroke(tint, lineWidth: 1.5))
                VStack(spacing: 0) {
                    Text(value)
                        .font(.system(size: side * 0.17, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                    Text(unit).font(.system(size: side * 0.075, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                }
                .frame(width: side * 0.62)
                .offset(y: r * 0.42)
                Text(title.uppercased())
                    .font(.system(size: side * 0.065, weight: .bold)).tracking(1)
                    .foregroundStyle(tint.opacity(0.9))
                    .offset(y: r * 0.86)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value) \(unit)")
    }
}

/// Open-arc "life left" gauge for a service: distance on one end, time on the other.
struct LifeGauge: View {
    let remaining: Double
    var tint: Color
    var body: some View {
        let f = min(max(remaining, 0), 1)
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(Color.secondary.opacity(0.15), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * f)
                .stroke(AngularGradient(colors: [tint.opacity(0.5), tint], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(max(270 * f, 1))),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(135))
                .shadow(color: tint.opacity(0.5), radius: 8)
        }
    }
}

// MARK: - Warning lights

struct Telltale: Identifiable {
    let id: String
    let symbol: String
    let label: String
    /// -1 = not tracked (dim), 0 = all good (green), 1 = due soon (yellow), 2 = overdue (red)
    let level: Int

    var color: Color {
        switch level {
        case 2: Theme.alert
        case 1: Theme.warn
        case 0: Theme.ok
        default: .white.opacity(0.16)
        }
    }
    var statusText: String {
        switch level {
        case 2: "overdue"
        case 1: "due soon"
        case 0: "all good"
        default: "not tracked"
        }
    }
}

struct TelltaleStrip: View {
    let lights: [Telltale]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(lights) { t in
                VStack(spacing: 4) {
                    Image(systemName: t.symbol)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(t.color)
                        // Green glows softly; yellow and red glow brighter, like a real cluster.
                        .shadow(color: t.level >= 0 ? t.color.opacity(t.level == 0 ? 0.45 : 0.9) : .clear,
                                radius: t.level == 0 ? 4 : 6)
                        .frame(height: 22)
                    Text(t.label).font(.system(size: 9, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(.white.opacity(t.level >= 0 ? 0.75 : 0.3))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(t.label): \(t.statusText)")
            }
        }
    }

    static func lights(for vehicles: [Vehicle]) -> [Telltale] {
        let schedules = vehicles.flatMap(\.allSchedules)
        func rank(_ s: MaintenanceSchedule.Status) -> Int {
            switch s { case .overdue: 2; case .dueSoon: 1; case .ok: 0 }
        }
        /// Worst status among the matching reminders; -1 when nothing is scheduled.
        func level(_ cats: Set<ServiceCategory>) -> Int {
            schedules.filter { cats.contains($0.category) }.map { rank($0.status) }.max() ?? -1
        }
        let soon = Calendar.current.date(byAdding: .day, value: 30, to: .now) ?? .now
        let expiries = vehicles.flatMap(\.documentsToWatch).filter { $0.type != .registration }.compactMap(\.expiryDate)
            + vehicles.compactMap(\.registrationExpiry)
        let docLevel = expiries.map { $0 < .now ? 2 : $0 < soon ? 1 : 0 }.max() ?? -1
        let covered: Set<ServiceCategory> = [.oilChange, .tires, .alignment, .brakes, .brakeFluid, .battery, .inspection]
        let rest = Set(ServiceCategory.allCases).subtracting(covered)
        return [
            Telltale(id: "oil", symbol: "oilcan.fill", label: "OIL", level: level([.oilChange])),
            Telltale(id: "tires", symbol: "tirepressure", label: "TIRES", level: level([.tires, .alignment])),
            Telltale(id: "brakes", symbol: "exclamationmark.brakesignal", label: "BRAKES", level: level([.brakes, .brakeFluid])),
            Telltale(id: "battery", symbol: "minus.plus.batteryblock.fill", label: "BATTERY", level: level([.battery])),
            Telltale(id: "inspect", symbol: "checkmark.seal.fill", label: "INSPECT", level: level([.inspection])),
            Telltale(id: "service", symbol: "wrench.adjustable.fill", label: "SERVICE", level: level(rest)),
            Telltale(id: "docs", symbol: "doc.text.fill", label: "DOCS", level: docLevel),
        ]
    }
}

// MARK: - Receipt edge

/// Rectangle with a zig-zag bottom edge, like a torn paper receipt.
struct ReceiptShape: Shape {
    var tooth: CGFloat = 8
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r: CGFloat = 14
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY - tooth))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - tooth))
        let count = max(Int(rect.width / (tooth * 2)), 1)
        let w = rect.width / CGFloat(count)
        for i in 0..<count {
            let x = rect.maxX - CGFloat(i) * w
            p.addLine(to: CGPoint(x: x - w / 2, y: rect.maxY))
            p.addLine(to: CGPoint(x: x - w, y: rect.maxY - tooth))
        }
        p.closeSubpath()
        return p
    }
}

/// Dashed separator line.
struct DashedLine: View {
    var color: Color = .black.opacity(0.25)
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: .zero)
                p.addLine(to: CGPoint(x: geo.size.width, y: 0))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .frame(height: 1)
    }
}

// MARK: - Appearance

enum AppearanceMode: String, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var label: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .system: "Match system"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

/// Ends text editing first so a number field you're still typing in (e.g. "74.99") is committed,
/// then runs the action on the next pass, once the field's value has reached its @State.
@MainActor func commitEditing(then action: @escaping () -> Void) {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    DispatchQueue.main.async { action() }
}
