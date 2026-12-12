import UIKit
import SwiftData

enum ReportKind: String {
    case custom, spending, maintenance
}

struct ReportConfig {
    var title: String = "Vehicle Cost Report"
    var vehicles: [Vehicle]
    var start: Date
    var end: Date
    var includeServices = true
    var includeFuel = true
    var includeExpenses = true
    var showPrices = true
    var includeReceiptThumbnails = false
    var kind: ReportKind = .custom

    /// Jan 1 – Dec 31 of the given year.
    static func yearBounds(_ year: Int) -> (Date, Date) {
        let cal = Calendar.current
        let start = cal.date(from: DateComponents(year: year, month: 1, day: 1))!
        let end = cal.date(byAdding: DateComponents(year: 1, second: -1), to: start)!
        return (start, end)
    }

    /// All spending (services, fuel, expenses) for the vehicles in one calendar year.
    static func spending(_ vehicles: [Vehicle], year: Int) -> ReportConfig {
        let (s, e) = yearBounds(year)
        var c = ReportConfig(title: "\(year) Spending Report", vehicles: vehicles, start: s, end: e)
        c.kind = .spending
        return c
    }

    /// Service and maintenance work for the vehicles in one calendar year.
    static func maintenance(_ vehicles: [Vehicle], year: Int) -> ReportConfig {
        let (s, e) = yearBounds(year)
        var c = ReportConfig(title: "\(year) Service & Maintenance Report", vehicles: vehicles, start: s, end: e,
                             includeServices: true, includeFuel: false, includeExpenses: false)
        c.kind = .maintenance
        return c
    }

    static func serviceHistory(for v: Vehicle) -> ReportConfig {
        let first = v.entries().last?.date ?? Date.now
        return ReportConfig(title: "Service History", vehicles: [v], start: first, end: .now,
                            includeServices: true, includeFuel: false, includeExpenses: false)
    }

    var kinds: Set<EntryKind> {
        var s = Set<EntryKind>()
        if includeServices { s.insert(.service) }
        if includeFuel { s.insert(.fuel) }
        if includeExpenses { s.insert(.expense) }
        return s
    }
    var endOfDay: Date { Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: end) ?? end }
    var startOfDay: Date { Calendar.current.startOfDay(for: start) }

    func entries(for v: Vehicle) -> [LogEntry] {
        v.entries(from: startOfDay, to: endOfDay).filter { kinds.contains($0.kind) }
    }
    var allEntries: [LogEntry] { vehicles.flatMap(entries(for:)).sorted { $0.date > $1.date } }
}

enum ReportGenerator {
    // MARK: CSV

    static func csv(_ config: ReportConfig) -> String {
        var rows = [["Date", "Vehicle", "Type", "Category", "Description", "Odometer", "Unit", "Amount", "Currency", "Vendor", "Address", "Notes", "Attachments"]]
        for e in config.allEntries.reversed() {
            rows.append([
                e.date.formatted(.iso8601.year().month().day()), e.vehicleName, e.kind.label, e.category, e.title,
                e.odometer > 0 ? String(Int(e.odometer)) : "", e.distanceUnit.abbr,
                config.showPrices ? String(format: "%.2f", e.amount) : "", e.currency, e.vendor, e.address.replacingOccurrences(of: "\n", with: ", "), e.notes, String(e.attachmentCount),
            ])
        }
        return rows.map { $0.map(escape).joined(separator: ",") }.joined(separator: "\r\n")
    }

    private static func escape(_ s: String) -> String {
        if s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    // MARK: PDF

    static func pdf(_ config: ReportConfig, context: ModelContext? = nil) -> Data {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        let margin: CGFloat = 40
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: {
            let f = UIGraphicsPDFRendererFormat()
            f.documentInfo = [kCGPDFContextTitle as String: config.title, kCGPDFContextCreator as String: "RevNote"]
            return f
        }())

        return renderer.pdfData { ctx in
            var y: CGFloat = 0
            var pageNumber = 0
            let width = page.width - margin * 2
            // Brand colors follow the color scheme chosen in Settings (print-friendly variant).
            let palette = PaletteStore.shared.current
            let accent = palette.accentLight
            let band = palette.cluster
            let tableHead = accent.withAlphaComponent(0.12)
            /// The RevNote logo (wordmark with the gauge "o"), shared with the app.
            @discardableResult
            func logo(at pt: CGPoint, size: CGFloat, dark: Bool) -> CGSize {
                RevNoteLogo.draw(at: pt, fontSize: size,
                                 colors: .init(rev: dark ? .white : .black, note: dark ? palette.accent : accent),
                                 in: ctx.cgContext)
            }

            func newPage() {
                ctx.beginPage()
                pageNumber += 1
                y = margin
                // Footer: accent hairline, logo + wordmark, date and page number.
                let fy = page.height - margin + 8
                accent.setFill()
                UIRectFill(CGRect(x: margin, y: fy - 6, width: width, height: 0.75))
                let lw = logo(at: CGPoint(x: margin, y: fy - 0.5), size: 9, dark: false).width
                draw("Generated \(Fmt.date(.now))", at: CGPoint(x: margin + lw + 8, y: fy + 1.5), font: .systemFont(ofSize: 7.5), color: .gray)
                draw("Page \(pageNumber)", at: CGPoint(x: margin, y: fy + 1.5), font: .systemFont(ofSize: 7.5), color: .gray, alignRight: width)
            }
            func ensure(_ h: CGFloat) { if y + h > page.height - margin - 10 { newPage() } }
            @discardableResult
            func text(_ s: String, font: UIFont, color: UIColor = .black, x: CGFloat = margin, w: CGFloat? = nil) -> CGFloat {
                let attr = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
                let box = attr.boundingRect(with: CGSize(width: w ?? width, height: .greatestFiniteMagnitude),
                                            options: [.usesLineFragmentOrigin], context: nil)
                ensure(box.height)
                attr.draw(with: CGRect(x: x, y: y, width: w ?? width, height: box.height), options: [.usesLineFragmentOrigin], context: nil)
                return box.height
            }
            /// A small titled table. Columns: (header, width, right-aligned).
            func miniTable(_ title: String, cols: [(String, CGFloat, Bool)], rows: [[String]], boldLast: Bool = false) {
                guard !rows.isEmpty else { return }
                ensure(40)
                y += 6
                accent.setFill()
                UIRectFill(CGRect(x: margin, y: y + 2, width: 3, height: 11))
                y += text(title, font: .boldSystemFont(ofSize: 11), color: accent, x: margin + 8, w: width - 8) + 3
                func head() {
                    tableHead.setFill()
                    UIRectFill(CGRect(x: margin, y: y, width: width, height: 15))
                    var x = margin + 4
                    for (name, w, right) in cols {
                        draw(name, at: CGPoint(x: x, y: y + 2.5), font: .boldSystemFont(ofSize: 8.5), color: accent,
                             alignRight: right ? w - 8 : nil, maxWidth: w - 6)
                        x += w
                    }
                    y += 17
                }
                head()
                for (i, row) in rows.enumerated() {
                    if y + 14 > page.height - margin - 10 { newPage(); head() }
                    let isTotal = boldLast && i == rows.count - 1
                    if isTotal {
                        UIColor(white: 0.2, alpha: 1).setStroke()
                        let line = UIBezierPath(); line.move(to: CGPoint(x: margin, y: y - 1)); line.addLine(to: CGPoint(x: margin + width, y: y - 1)); line.lineWidth = 0.5; line.stroke()
                    } else if i % 2 == 1 {
                        UIColor(white: 0.975, alpha: 1).setFill()
                        UIRectFill(CGRect(x: margin, y: y - 1, width: width, height: 14))
                    }
                    var x = margin + 4
                    for (ci, (_, w, right)) in cols.enumerated() where ci < row.count {
                        draw(row[ci], at: CGPoint(x: x, y: y), font: isTotal ? .boldSystemFont(ofSize: 8.5) : .systemFont(ofSize: 8.5),
                             color: .black, alignRight: right ? w - 8 : nil, maxWidth: w - 6)
                        x += w
                    }
                    y += 14
                }
                y += 10
            }

            newPage()
            // Header band: dark like the instrument cluster, with the logo, wordmark and an accent glow.
            let bandRect = CGRect(x: margin, y: y, width: width, height: 70)
            ctx.cgContext.saveGState()
            UIBezierPath(roundedRect: bandRect, cornerRadius: 10).addClip()
            band.setFill(); UIRectFill(bandRect)
            // Opaque colors only: PDF viewers draw see-through gradients with hard edges.
            func mix(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
                var (ar, ag, ab, aa): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
                var (br, bg, bb, ba): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
                a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa); b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
                return UIColor(red: ar + (br - ar) * t, green: ag + (bg - ag) * t, blue: ab + (bb - ab) * t, alpha: 1)
            }
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [band.cgColor, band.cgColor, mix(band, accent, 0.18).cgColor, mix(band, accent, 0.38).cgColor] as CFArray,
                                  locations: [0, 0.45, 0.8, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: CGPoint(x: bandRect.minX, y: bandRect.midY),
                                                 end: CGPoint(x: bandRect.maxX, y: bandRect.midY), options: [])
            }
            palette.accent.setFill()
            UIRectFill(CGRect(x: bandRect.minX, y: bandRect.maxY - 3, width: bandRect.width, height: 3))
            ctx.cgContext.restoreGState()
            let tx = margin + 16
            draw(config.title, at: CGPoint(x: tx, y: y + 13), font: .boldSystemFont(ofSize: 19), color: .white, maxWidth: width - 190)
            draw("\(Fmt.date(config.startOfDay)) – \(Fmt.date(config.endOfDay))", at: CGPoint(x: tx, y: y + 39),
                 font: .systemFont(ofSize: 10.5), color: UIColor(white: 1, alpha: 0.75))
            let wmSize = RevNoteLogo.size(fontSize: 17)
            logo(at: CGPoint(x: bandRect.maxX - 14 - wmSize.width, y: y + 10), size: 17, dark: true)
            draw("Vehicle Records", at: CGPoint(x: bandRect.maxX - 114, y: y + 32), font: .systemFont(ofSize: 8), color: UIColor(white: 1, alpha: 0.55), alignRight: 100)
            y += 86

            var grand: [String: Double] = [:]
            for v in config.vehicles {
                let entries = config.entries(for: v)
                ensure(120)
                // Vehicle block
                if let d = v.photoData, let img = UIImage(data: d) {
                    let r = CGRect(x: margin, y: y, width: 72, height: 54)
                    UIBezierPath(roundedRect: r, cornerRadius: 6).addClip()
                    img.draw(in: aspectFill(img.size, in: r))
                    ctx.cgContext.resetClip()
                }
                let infoX = v.photoData == nil ? margin : margin + 84
                let startY = y
                text(v.displayName, font: .boldSystemFont(ofSize: 15), x: infoX, w: width - (infoX - margin))
                y += 18
                var info: [String] = []
                if !v.subtitle.isEmpty { info.append(v.subtitle) }
                if !v.vin.isEmpty { info.append("VIN \(v.vin)") }
                if !v.plate.isEmpty { info.append("Plate \(v.plate.uppercased())") }
                if let reg = v.registrationExpiry { info.append("Reg. expires \(reg.formatted(.dateTime.month(.abbreviated).year()))") }
                info.append("Odometer \(Fmt.distance(v.odometer, v.distanceUnit))")
                y += text(info.joined(separator: "  ·  "), font: .systemFont(ofSize: 9.5), color: .darkGray, x: infoX, w: width - (infoX - margin))
                y = max(y, startY + 58) + 6

                // Summary
                let s = VehicleSummary.make(v, from: config.startOfDay, to: config.endOfDay)
                if config.showPrices {
                    var parts: [String] = []
                    if config.includeServices { parts.append("Service \(Fmt.money(s.serviceCost, v.currencyCode))") }
                    if config.includeFuel { parts.append("Fuel \(Fmt.money(s.fuelCost, v.currencyCode))") }
                    if config.includeExpenses { parts.append("Expenses \(Fmt.money(s.expenseCost, v.currencyCode))") }
                    let total = entries.reduce(0) { $0 + $1.amount }
                    grand[v.currencyCode, default: 0] += total
                    parts.append("Total \(Fmt.money(total, v.currencyCode))")
                    if s.distanceDriven > 0 {
                        parts.append("\(Fmt.distance(s.distanceDriven, v.distanceUnit)) driven · \(Fmt.money(total / s.distanceDriven, v.currencyCode))/\(v.distanceUnit.abbr)")
                    }
                    y += text(parts.joined(separator: "   "), font: .systemFont(ofSize: 10, weight: .semibold), color: accent) + 4
                }
                if config.includeFuel, !v.allFuel.isEmpty {
                    let fs = FuelStats.compute(v.allFuel.filter { $0.date >= config.startOfDay && $0.date <= config.endOfDay }, unit: v.distanceUnit)
                    y += text("Average fuel economy: \(fs.averageLabel)", font: .systemFont(ofSize: 9.5), color: .darkGray) + 4
                }

                let cur = v.currencyCode
                let total = entries.reduce(0) { $0 + $1.amount }
                func pct(_ x: Double) -> String {
                    guard total > 0 else { return "" }
                    let p = x / total * 100
                    return p > 0 && p < 0.5 ? "<1%" : "\(Int(p.rounded()))%"
                }

                if config.kind == .spending && config.showPrices && !entries.isEmpty {
                    // By category
                    let groups = Dictionary(grouping: entries) { "\($0.kind.label)|\($0.category)" }
                    let catRows: [[String]] = groups
                        .map { (key: $0.key, sum: $0.value.reduce(0) { $0 + $1.amount }, n: $0.value.count) }
                        .sorted { $0.sum > $1.sum }
                        .map { g in
                            let parts = g.key.split(separator: "|", maxSplits: 1).map(String.init)
                            return [parts.last ?? "", parts.first ?? "", "\(g.n)", Fmt.money(g.sum, cur), pct(g.sum)]
                        } + [["Total", "", "\(entries.count)", Fmt.money(total, cur), "100%"]]
                    miniTable("Spending by Category",
                              cols: [("Category", 200, false), ("Type", 90, false), ("Entries", 60, true), ("Amount", 110, true), ("Share", 72, true)],
                              rows: catRows, boldLast: true)

                    // By month
                    let byMonth = Dictionary(grouping: entries) { $0.date.startOfMonth }
                    func sum(_ es: [LogEntry], _ k: EntryKind) -> Double { es.filter { $0.kind == k }.reduce(0) { $0 + $1.amount } }
                    let monthRows: [[String]] = byMonth.keys.sorted().map { m in
                        let es = byMonth[m]!
                        return [m.formatted(.dateTime.month(.wide)),
                                Fmt.money(sum(es, .service), cur), Fmt.money(sum(es, .fuel), cur),
                                Fmt.money(sum(es, .expense), cur), Fmt.money(es.reduce(0) { $0 + $1.amount }, cur)]
                    } + [["Total", Fmt.money(sum(entries, .service), cur), Fmt.money(sum(entries, .fuel), cur),
                          Fmt.money(sum(entries, .expense), cur), Fmt.money(total, cur)]]
                    miniTable("Spending by Month",
                              cols: [("Month", 132, false), ("Service", 100, true), ("Fuel", 100, true), ("Expenses", 100, true), ("Total", 100, true)],
                              rows: monthRows, boldLast: true)
                    ensure(30)
                    y += 6
                    accent.setFill(); UIRectFill(CGRect(x: margin, y: y + 2, width: 3, height: 11))
                    y += text("All entries", font: .boldSystemFont(ofSize: 11), color: accent, x: margin + 8, w: width - 8) + 3
                }

                if config.kind == .maintenance {
                    let services = v.allServices.filter { $0.date >= config.startOfDay && $0.date <= config.endOfDay }
                    if !services.isEmpty {
                        let groups = Dictionary(grouping: services) { $0.category.label }
                        let rows: [[String]] = groups.keys.sorted().map { name in
                            let list = groups[name]!.sorted { $0.date > $1.date }
                            let last = list[0]
                            var r = [name, "\(list.count)", Fmt.date(last.date), last.odometer > 0 ? Fmt.distance(last.odometer, v.distanceUnit) : "—"]
                            if config.showPrices { r.append(Fmt.money(list.reduce(0) { $0 + $1.totalCost }, cur)) }
                            return r
                        }
                        var cols: [(String, CGFloat, Bool)] = [("Service", 190, false), ("Times", 50, true), ("Last Done", 110, false), ("At Odometer", 100, true)]
                        if config.showPrices { cols.append(("Cost", 82, true)) }
                        miniTable("Maintenance Summary", cols: cols, rows: rows)
                    }
                    let schedules = (v.schedules ?? []).sorted { ($0.nextDate ?? .distantFuture) < ($1.nextDate ?? .distantFuture) }
                    if !schedules.isEmpty {
                        let rows: [[String]] = schedules.map { s in
                            let status: String = switch s.status { case .overdue: "Overdue"; case .dueSoon: "Due soon"; default: "OK" }
                            return [s.title.isEmpty ? s.category.label : s.title,
                                    s.nextDate.map { Fmt.date($0) } ?? "—",
                                    s.nextOdometer.map { Fmt.distance($0, v.distanceUnit) } ?? "—",
                                    status]
                        }
                        miniTable("Upcoming Maintenance",
                                  cols: [("Item", 210, false), ("Next Due", 110, false), ("Or At", 110, true), ("Status", 102, false)],
                                  rows: rows)
                    }
                    if !entries.isEmpty {
                        ensure(30)
                        y += 6
                        accent.setFill(); UIRectFill(CGRect(x: margin, y: y + 2, width: 3, height: 11))
                        y += text("Service Log", font: .boldSystemFont(ofSize: 11), color: accent, x: margin + 8, w: width - 8) + 3
                    }
                }

                // Table
                let cols: [(String, CGFloat)] = config.showPrices
                    ? [("Date", 64), ("Type", 52), ("Description", 196), ("Odometer", 66), ("Shop", 90), ("Amount", 64)]
                    : [("Date", 70), ("Type", 60), ("Description", 246), ("Odometer", 70), ("Shop", 86)]
                func header() {
                    ensure(18)
                    tableHead.setFill()
                    UIRectFill(CGRect(x: margin, y: y, width: width, height: 16))
                    var x = margin + 4
                    for (name, w) in cols {
                        draw(name, at: CGPoint(x: x, y: y + 3), font: .boldSystemFont(ofSize: 8.5), color: accent,
                             alignRight: name == "Amount" ? w - 8 : nil)
                        x += w
                    }
                    y += 18
                }
                header()
                if entries.isEmpty {
                    y += text("No entries in this period.", font: .italicSystemFont(ofSize: 9), color: .gray) + 6
                }
                for (i, e) in entries.reversed().enumerated() {
                    var desc = e.title
                    if !e.notes.isEmpty { desc += " — \(e.notes)" }
                    if let context {
                        let addr = (context.model(for: e.id) as? FuelLog)?.stationAddress
                            ?? (context.model(for: e.id) as? Expense)?.vendorAddress ?? ""
                        if !addr.isEmpty { desc += "\nAt: " + addr.replacingOccurrences(of: "\n", with: ", ") }
                    }
                    if config.kind == .maintenance, let context, let svc = context.model(for: e.id) as? ServiceRecord {
                        let parts = (svc.partUsages ?? []).map { u in
                            let n = u.part?.name ?? u.partName
                            return u.quantity == 1 ? n : "\(n) ×\(Fmt.number(u.quantity))"
                        }.filter { !$0.isEmpty }
                        if svc.isDIY {
                            desc += " (DIY)"
                            let store = [svc.vendor, svc.shopName, svc.shopAddress.replacingOccurrences(of: "\n", with: ", ")]
                                .filter { !$0.isEmpty }
                            if !store.isEmpty { desc += "\nParts bought at: " + store.joined(separator: " · ") }
                        } else {
                            // The company is already in the Shop column; add the location and address.
                            let place = [svc.shopName, svc.shopAddress.replacingOccurrences(of: "\n", with: ", ")]
                                .filter { !$0.isEmpty }
                            if !place.isEmpty { desc += "\nDone at: " + place.joined(separator: " · ") }
                        }
                        if !parts.isEmpty { desc += "\nParts: " + parts.joined(separator: ", ") }
                    }
                    let descAttr = NSAttributedString(string: desc, attributes: [.font: UIFont.systemFont(ofSize: 8.5)])
                    let descW = cols[2].1 - 8
                    let h = max(14, ceil(descAttr.boundingRect(with: CGSize(width: descW, height: 200), options: .usesLineFragmentOrigin, context: nil).height) + 4)
                    if y + h > page.height - margin - 10 { newPage(); header() }
                    if i % 2 == 1 {
                        UIColor(white: 0.975, alpha: 1).setFill()
                        UIRectFill(CGRect(x: margin, y: y - 1, width: width, height: h))
                    }
                    var x = margin + 4
                    let values: [String] = {
                        var v = [e.date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year(.twoDigits)), e.kind.label, "",
                                 e.odometer > 0 ? Fmt.number(e.odometer) : "", e.vendor]
                        if config.showPrices { v.append(Fmt.money(e.amount, e.currency)) }
                        return v
                    }()
                    for (ci, (name, w)) in cols.enumerated() {
                        if ci == 2 {
                            descAttr.draw(with: CGRect(x: x, y: y, width: descW, height: h), options: .usesLineFragmentOrigin, context: nil)
                        } else {
                            draw(values[ci], at: CGPoint(x: x, y: y), font: .systemFont(ofSize: 8.5), color: .black,
                                 alignRight: name == "Amount" ? w - 8 : nil, maxWidth: w - 6)
                        }
                        x += w
                    }
                    y += h
                }

                // Receipt thumbnails
                if config.includeReceiptThumbnails, let context {
                    let images: [UIImage] = entries.flatMap { e -> [UIImage] in
                        let atts: [Attachment]
                        switch context.model(for: e.id) {
                        case let s as ServiceRecord: atts = s.attachments ?? []
                        case let f as FuelLog: atts = f.attachments ?? []
                        case let x as Expense: atts = x.attachments ?? []
                        default: atts = []
                        }
                        return atts.filter { !$0.isPDF }.compactMap { $0.data.flatMap(UIImage.init(data:)) }
                    }
                    if !images.isEmpty {
                        y += 8
                        y += text("Receipts", font: .boldSystemFont(ofSize: 11)) + 4
                        var x = margin
                        let thumb: CGFloat = 100
                        for img in images {
                            if x + thumb > page.width - margin { x = margin; y += thumb * 1.3 + 8 }
                            ensure(thumb * 1.3)
                            let r = CGRect(x: x, y: y, width: thumb, height: thumb * 1.3)
                            img.draw(in: aspectFit(img.size, in: r))
                            UIColor.lightGray.setStroke()
                            UIBezierPath(rect: r).stroke()
                            x += thumb + 8
                        }
                        y += thumb * 1.3 + 8
                    }
                }
                y += 16
            }

            if config.vehicles.count > 1 && config.showPrices {
                ensure(30)
                let s = grand.map { Fmt.money($0.value, $0.key) }.joined(separator: " + ")
                text("All vehicles: \(s)", font: .boldSystemFont(ofSize: 12), color: accent)
            }
        }
    }

    private static func draw(_ s: String, at p: CGPoint, font: UIFont, color: UIColor, alignRight width: CGFloat? = nil, maxWidth: CGFloat? = nil) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        if width != nil { style.alignment = .right }
        let attr = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
        let w = width ?? maxWidth ?? attr.size().width + 1
        attr.draw(in: CGRect(x: p.x, y: p.y, width: w, height: font.lineHeight + 2))
    }

    private static func aspectFill(_ size: CGSize, in r: CGRect) -> CGRect {
        let scale = max(r.width / size.width, r.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
    }
    private static func aspectFit(_ size: CGSize, in r: CGRect) -> CGRect {
        let scale = min(r.width / size.width, r.height / size.height)
        let w = size.width * scale, h = size.height * scale
        return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
    }

    // MARK: Files & printing

    static func writeTemp(_ data: Data, name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Reports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try? data.write(to: url, options: .atomic)
        return url
    }

    static func fileName(_ config: ReportConfig, ext: String) -> String {
        let who = config.vehicles.count == 1 ? config.vehicles[0].displayName : "All vehicles"
        let safe = "\(config.title) - \(who) - \(Date.now.formatted(.iso8601.year().month().day()))"
            .replacingOccurrences(of: "/", with: "-")
        return "\(safe).\(ext)"
    }

    @MainActor
    static func print(pdf: Data, jobName: String) {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        controller.printInfo = info
        controller.printingItem = pdf
        controller.present(animated: true)
    }
}
