import Foundation

// Factory maintenance plans, warranties and owner's manuals for specific vehicles.
// Intervals are summarized in RevNote's own words from each manufacturer's official
// owner's manual / warranty & maintenance guide (sources are listed on each profile).
// Always defer to the vehicle's own manual and the oil-life monitor.

struct FactoryManual: Identifiable, Hashable {
    var id: String { url }
    let title: String
    /// Who this edition applies to, e.g. "Built in Japan (VIN starts with J)".
    let appliesTo: String
    let url: String
    let megabytes: Double
    /// VIN prefixes that pick this edition automatically.
    var vinPrefixes: [String] = []
    var isWarrantyGuide = false
    var isQuickGuide = false
    /// The full owner's manual, as opposed to a booklet that covers every build.
    var isOwnersManual: Bool { !isWarrantyGuide && !isQuickGuide }
}

struct WarrantyTerm: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let years: Int
    /// 0 = unlimited mileage.
    let miles: Double
    let covers: String
    var note: String = ""
    /// When coverage doesn't count from the in-service date and 0 miles.
    var startDate: Date?
    var startMiles: Double = 0
    var deductible: String?

    /// For sentences that add the word "warranty" themselves.
    var shortName: String { name.hasSuffix(" warranty") ? String(name.dropLast(9)) : name }

    var label: String {
        if years == 0 { return "\(Fmt.number(miles)) mi" }
        return miles > 0 ? "\(years) yr / \(Fmt.number(miles)) mi" : "\(years) yr / unlimited mi"
    }
}

struct PlanItem: Identifiable, Hashable {
    let id: String
    let title: String
    let category: ServiceCategory
    /// Repeat interval after the first service. 0 = not distance based.
    let everyMiles: Double
    /// Repeat interval in months. 0 = not time based.
    let everyMonths: Int
    /// First service; defaults to the repeat interval.
    var firstMiles: Double? = nil
    var firstMonths: Int? = nil
    /// Only for severe use (off-road, towing, dusty roads, short trips...).
    var severeOnly = false
    var detail: String = ""

    var startMiles: Double { firstMiles ?? everyMiles }
    var startMonths: Int { firstMonths ?? everyMonths }

    /// The mileage this item falls due at within (low, high], if any.
    func dueMiles(after low: Double, through high: Double) -> Double? {
        guard everyMiles > 0, high >= startMiles else { return nil }
        var due = startMiles
        while due <= low { due += everyMiles }
        return due <= high ? due : nil
    }
    var intervalText: String {
        var parts: [String] = []
        if everyMiles > 0 {
            if let f = firstMiles, f != everyMiles {
                parts.append("first at \(Fmt.number(f)) mi, then every \(Fmt.number(everyMiles)) mi")
            } else {
                parts.append("every \(Fmt.number(everyMiles)) mi")
            }
        }
        if everyMonths > 0 {
            let m = startMonths
            let t = m % 12 == 0 ? "\(m / 12) yr" : "\(m) mo"
            parts.append(everyMiles > 0 ? "or \(t)" : "every \(t)")
        }
        return parts.joined(separator: " ")
    }
}

struct FactoryProfile: Identifiable, Hashable {
    let id: String
    let name: String
    let make: String
    /// Lowercased words that must all appear in "model + trim + name".
    let modelKeywords: [String]
    let years: ClosedRange<Int>
    /// Odometer step used for the milestone timeline.
    let milestoneStep: Double
    let summary: String
    let manuals: [FactoryManual]
    let warranties: [WarrantyTerm]
    let items: [PlanItem]
    let tips: [String]
    let sources: [(title: String, url: String)]

    static func == (a: FactoryProfile, b: FactoryProfile) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    func items(severe: Bool) -> [PlanItem] { items.filter { severe || !$0.severeOnly } }

    /// Milestones (e.g. every 10,000 mi) with the items due at each.
    /// Items due in each step up to the milestone, e.g. a 12,000-mile item shows at the 20K visit.
    func milestones(severe: Bool, through limit: Double = 150_000) -> [(miles: Double, items: [(item: PlanItem, at: Double)])] {
        stride(from: milestoneStep, through: limit, by: milestoneStep).compactMap { m in
            let due = items(severe: severe).compactMap { i in i.dueMiles(after: m - milestoneStep, through: m).map { (i, $0) } }
            return due.isEmpty ? nil : (m, due)
        }
    }

    /// The manual edition for this vehicle's VIN, if the VIN decides it.
    func manual(forVIN vin: String) -> FactoryManual? {
        let v = vin.uppercased().trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty else { return nil }
        let owners = manuals.filter { $0.isOwnersManual && $0.vinPrefixes.contains { v.hasPrefix($0) } }
        return owners.count == 1 ? owners.first : nil
    }
}

enum FactoryCatalog {
    static let all: [FactoryProfile] = [jeepWrangler4xe2025, rav4Hybrid2024]

    static func profile(id: String) -> FactoryProfile? { all.first { $0.id == id } }

    /// Best match for a vehicle's make, model, trim and year.
    static func match(make: String, model: String, trim: String, name: String = "", year: Int) -> FactoryProfile? {
        // Ignore spaces and punctuation, so "Rav 4", "RAV-4" and "RAV4" all match.
        let hay = "\(model) \(trim) \(name)".lowercased().filter { $0.isLetter || $0.isNumber }
        let mk = make.lowercased().trimmingCharacters(in: .whitespaces)
        return all.first { p in
            p.years.contains(year) && mk == p.make.lowercased()
                && p.modelKeywords.allSatisfy { k in k.split(separator: "|").contains { hay.contains($0) } }
        }
    }

    static func profile(for v: Vehicle) -> FactoryProfile? {
        if let p = profile(id: v.factoryProfileID) { return p }
        return match(make: v.make, model: v.model, trim: v.trim, name: v.name, year: v.year)
    }

    // MARK: 2025 Jeep Wrangler 4xe (2.0L turbo plug-in hybrid)

    static let jeepWrangler4xe2025 = FactoryProfile(
        id: "jeep-wrangler-4xe-2025",
        name: "2025 Jeep Wrangler 4xe",
        make: "Jeep",
        modelKeywords: ["wrangler", "4xe|phev|hybrid"],
        years: 2025...2025,
        milestoneStep: 10_000,
        summary: "Service when the oil-change indicator comes on, and never more than 10,000 miles or 12 months apart. Bigger items follow the mileage chart below.",
        manuals: [
            FactoryManual(title: "2025 Jeep Wrangler Owner's Manual",
                          appliesTo: "All 2025 Wranglers, including 4xe (U.S.)",
                          url: "https://vehicleinfo.mopar.com/assets/publications/en-us/Jeep/2025/Wrangler/106666_25_JL_OM_EN_USC_DIGITAL_E4.pdf",
                          megabytes: 27.9),
            FactoryManual(title: "2025 Jeep Warranty Booklet",
                          appliesTo: "All 2025 Jeep vehicles (U.S.)",
                          url: "https://vehicleinfo.mopar.com/assets/publications/en-us/Jeep/2025/103465_25_J_GW_EN_US_DIGITAL_E1_V2.pdf",
                          megabytes: 0.4, isWarrantyGuide: true),
        ],
        warranties: [
            WarrantyTerm(name: "Basic limited warranty", years: 3, miles: 36_000, covers: "Bumper-to-bumper: most parts of the vehicle."),
            WarrantyTerm(name: "Powertrain", years: 5, miles: 60_000, covers: "Engine, transmission, transfer case and axles."),
            WarrantyTerm(name: "High-voltage battery", years: 8, miles: 100_000, covers: "The plug-in hybrid's lithium-ion battery.",
                         note: "10 yr / 150,000 mi in California and other TZEV states."),
            WarrantyTerm(name: "Emissions (PHEV)", years: 8, miles: 100_000, covers: "Emission-control components on plug-in hybrids."),
            WarrantyTerm(name: "Rust-through, outer panels", years: 5, miles: 0, covers: "Outer body panels that rust through.",
                         note: "All panels: 3 yr / unlimited mi."),
        ],
        items: [
            PlanItem(id: "oil", title: "Oil & Filter Change", category: .oilChange, everyMiles: 10_000, everyMonths: 12,
                     detail: "Sooner if the oil-change indicator comes on; oil ages even when the 4xe runs mostly on electric. Each visit also checks the 12-volt battery, CV/U-joints, brakes, cooling system, exhaust and door-latch grease (and the engine air filter if you drive off-road)."),
            PlanItem(id: "rotate", title: "Tire Rotation", category: .tires, everyMiles: 10_000, everyMonths: 12,
                     detail: "At every oil change, or at the first sign of uneven wear."),
            PlanItem(id: "cabin", title: "Cabin Air Filter", category: .filters, everyMiles: 12_000, everyMonths: 0),
            PlanItem(id: "suspension", title: "Suspension & Brake Inspection", category: .brakes, everyMiles: 20_000, everyMonths: 24,
                     detail: "Front and rear suspension, tie-rod ends, brake linings; adjust the parking brake."),
            PlanItem(id: "axle-inspect", title: "Inspect Front Axle Fluid", category: .frontDifferential, everyMiles: 40_000, everyMonths: 48,
                     firstMiles: 20_000, firstMonths: 24, detail: "Front differential."),
            PlanItem(id: "axle-inspect-rear", title: "Inspect Rear Axle Fluid", category: .rearDifferential, everyMiles: 40_000, everyMonths: 48,
                     firstMiles: 20_000, firstMonths: 24, detail: "Rear differential."),
            PlanItem(id: "engine-air", title: "Engine Air Filter", category: .filters, everyMiles: 30_000, everyMonths: 36),
            PlanItem(id: "tcase-inspect", title: "Inspect Transfer Case Fluid", category: .transferCase, everyMiles: 60_000, everyMonths: 72,
                     firstMiles: 30_000, firstMonths: 36),
            PlanItem(id: "plugs", title: "Spark Plugs (2.0L)", category: .sparkPlugs, everyMiles: 60_000, everyMonths: 0,
                     detail: "Mileage only; there is no time limit for spark plugs."),
            PlanItem(id: "coolant", title: "Coolant Flush (Engine, Electronics, Battery)", category: .coolant, everyMiles: 50_000, everyMonths: 60,
                     firstMiles: 100_000, firstMonths: 120, detail: "Engine, power-electronics and high-voltage battery coolant loops."),
            PlanItem(id: "pcv", title: "Inspect PCV Valve", category: .inspection, everyMiles: 100_000, everyMonths: 0),
            PlanItem(id: "axle-change", title: "Change Front Axle Fluid", category: .frontDifferential, everyMiles: 40_000, everyMonths: 48, severeOnly: true,
                     detail: "If you drive off-road or tow often."),
            PlanItem(id: "axle-change-rear", title: "Change Rear Axle Fluid", category: .rearDifferential, everyMiles: 40_000, everyMonths: 48, severeOnly: true,
                     detail: "If you drive off-road or tow often."),
            PlanItem(id: "tcase-change", title: "Change Transfer Case Fluid", category: .transferCase, everyMiles: 60_000, everyMonths: 72, severeOnly: true,
                     detail: "If you tow often (or for fleet, taxi or police use)."),
        ],
        tips: [
            "Once a month or before a long trip: check oil level, washer fluid, tire pressures and wear, coolant and brake fluid, and all lights.",
            "Grease the door hinges with white lithium grease twice a year.",
            "If the oil-change indicator comes on, service within the next 500 miles.",
        ],
        sources: [
            ("2025 Jeep Wrangler Owner's Manual, Servicing and Maintenance (pp. 294–298)",
             "https://vehicleinfo.mopar.com/assets/publications/en-us/Jeep/2025/Wrangler/106666_25_JL_OM_EN_USC_DIGITAL_E4.pdf"),
            ("2025 Jeep Warranty Booklet", "https://vehicleinfo.mopar.com/assets/publications/en-us/Jeep/2025/103465_25_J_GW_EN_US_DIGITAL_E1_V2.pdf"),
        ]
    )

    // MARK: 2024 Toyota RAV4 Hybrid

    static let rav4Hybrid2024 = FactoryProfile(
        id: "toyota-rav4-hybrid-2024",
        name: "2024 Toyota RAV4 Hybrid",
        make: "Toyota",
        modelKeywords: ["rav4", "hybrid|hv"],
        years: 2024...2024,
        milestoneStep: 5_000,
        summary: "Toyota schedules a visit every 5,000 miles or 6 months, whichever comes first. Oil changes are every 10,000 miles or 12 months with the recommended 0W-16 synthetic oil.",
        manuals: [
            FactoryManual(title: "2024 RAV4 Hybrid Owner's Manual (Japan-Built)",
                          appliesTo: "Built in Japan: VIN starts with J",
                          url: "https://assets.sipb.toyota.com/publications/en/om-s/OM42F52U/pdf/OM42F52U.pdf",
                          megabytes: 20.2, vinPrefixes: ["J"]),
            FactoryManual(title: "2024 RAV4 Hybrid Owner's Manual (Canada-Built, Through June 2024)",
                          appliesTo: "Built in Canada (VIN starts with 2) through June 2024",
                          url: "https://assets.sipb.toyota.com/publications/en/om-s/OM0R149U/pdf/OM0R149U.pdf",
                          megabytes: 20.2),
            FactoryManual(title: "2024 RAV4 Hybrid Owner's Manual (Canada-Built, From July 2024)",
                          appliesTo: "Built in Canada (VIN starts with 2) from July 2024",
                          url: "https://assets.sipb.toyota.com/publications/en/om-s/OM0R071U/pdf/OM0R071U.pdf",
                          megabytes: 20.4),
            FactoryManual(title: "2024 RAV4 Hybrid Warranty & Maintenance Guide",
                          appliesTo: "All 2024 RAV4 Hybrids (U.S.)",
                          url: "https://assets.sipb.toyota.com/publications/en/omms-s/T-MMS-24RAV4HV/pdf/T-MMS-24RAV4HV.pdf",
                          megabytes: 1.6, isWarrantyGuide: true),
            FactoryManual(title: "2024 RAV4 Quick Reference Guide",
                          appliesTo: "All 2024 RAV4 and RAV4 Hybrids: controls, warning lights and features at a glance",
                          url: "https://assets.sipb.toyota.com/publications/en/om-s/OM24V1QRG/pdf/OM24V1QRG.pdf",
                          megabytes: 7.3, isQuickGuide: true),
        ],
        warranties: [
            WarrantyTerm(name: "Basic warranty", years: 3, miles: 36_000, covers: "Defects in Toyota-supplied parts.",
                         note: "A/C recharge, alignment and wheel balancing: 1 yr / 12,000 mi."),
            WarrantyTerm(name: "Powertrain", years: 5, miles: 60_000, covers: "Engine, transmission/transaxle and drive system."),
            WarrantyTerm(name: "Restraint systems", years: 5, miles: 60_000, covers: "Seat belts and airbags."),
            WarrantyTerm(name: "Hybrid system", years: 8, miles: 100_000, covers: "Hybrid control and battery control modules, inverter with converter."),
            WarrantyTerm(name: "Hybrid battery", years: 10, miles: 150_000, covers: "The hybrid (high-voltage) battery."),
            WarrantyTerm(name: "Rust-through", years: 5, miles: 0, covers: "Original body panels that rust through."),
        ],
        items: [
            PlanItem(id: "rotate", title: "Tire Rotation & 5K Check", category: .tires, everyMiles: 5_000, everyMonths: 6,
                     detail: "Rotate tires, look over brake pads and discs, top up fluids, check wiper blades and the hybrid-battery intake filter."),
            PlanItem(id: "oil", title: "Oil & Filter Change", category: .oilChange, everyMiles: 10_000, everyMonths: 12,
                     detail: "With 0W-16 synthetic. If other oil was used, change at the next 5,000-mile visit."),
            PlanItem(id: "inspect15", title: "Multi-Point Inspection", category: .inspection, everyMiles: 15_000, everyMonths: 18,
                     detail: "Ball joints, brake lines, cabin filter, drive-shaft boots, engine/inverter coolant, exhaust, radiator, steering."),
            PlanItem(id: "hv-filter", title: "Clean Hybrid Battery Intake Filter", category: .filters, everyMiles: 20_000, everyMonths: 24,
                     detail: "Look at it every 5,000 miles and clean it sooner if it's dusty."),
            PlanItem(id: "cabin", title: "Cabin Air Filter", category: .filters, everyMiles: 30_000, everyMonths: 36),
            PlanItem(id: "engine-air", title: "Engine Air Filter", category: .filters, everyMiles: 30_000, everyMonths: 36),
            PlanItem(id: "coolant", title: "Engine Coolant", category: .coolant, everyMiles: 50_000, everyMonths: 60,
                     firstMiles: 100_000, firstMonths: 120),
            PlanItem(id: "plugs", title: "Spark Plugs", category: .sparkPlugs, everyMiles: 120_000, everyMonths: 144,
                     detail: "Required to keep the emissions warranty."),
            PlanItem(id: "inverter", title: "Inverter Coolant", category: .coolant, everyMiles: 50_000, everyMonths: 60,
                     firstMiles: 150_000, firstMonths: 180),
            PlanItem(id: "oil-severe", title: "Oil & Filter (Severe Use)", category: .oilChange, everyMiles: 5_000, everyMonths: 6, severeOnly: true,
                     detail: "Dirt or dusty roads, towing or roof loads, short trips under 5 miles in freezing weather, or lots of idling."),
            PlanItem(id: "atf", title: "Transmission Fluid & Rear Differential Oil", category: .transmissionFluid, everyMiles: 60_000, everyMonths: 72, severeOnly: true,
                     detail: "If you tow, carry a roof load or regularly carry heavy loads."),
        ],
        tips: [
            "Reset the oil maintenance reminder on the dashboard after each 5,000-mile visit.",
            "Driving on dusty roads? Also check the engine air filter, ball joints and steering boots at each visit.",
        ],
        sources: [
            ("Toyota 2024 RAV4 Hybrid Warranty & Maintenance Guide", "https://assets.sipb.toyota.com/publications/en/omms-s/T-MMS-24RAV4HV/pdf/T-MMS-24RAV4HV.pdf"),
            ("Toyota Owner's Manuals & Warranty Information", "https://www.toyota.com/owners/warranty-owners-manuals/"),
        ]
    )
}

// MARK: - Warranty status

struct WarrantyStatus {
    let term: WarrantyTerm
    let endDate: Date?
    let endMiles: Double?
    let odometer: Double

    init(term: WarrantyTerm, vehicle: Vehicle) {
        self.term = term
        odometer = vehicle.odometer
        endDate = term.years == 0 ? nil : (term.startDate ?? vehicle.warrantyStart).flatMap { Calendar.current.date(byAdding: .year, value: term.years, to: $0) }
        endMiles = term.miles > 0 ? term.startMiles + term.miles : nil
    }

    var isExpired: Bool {
        if let d = endDate, d < .now { return true }
        if let m = endMiles, odometer >= m { return true }
        return false
    }
    /// Within 90 days or 3,000 miles of ending.
    var isEndingSoon: Bool {
        guard !isExpired else { return false }
        if let d = endDate, d < Calendar.current.date(byAdding: .day, value: 90, to: .now)! { return true }
        if let m = endMiles, odometer >= m - 3_000 { return true }
        return false
    }
    /// Fraction of coverage used (the larger of time and distance).
    var used: Double {
        var u = 0.0
        if let d = endDate {
            let start = Calendar.current.date(byAdding: .year, value: -term.years, to: d)!
            u = max(u, Date.now.timeIntervalSince(start) / d.timeIntervalSince(start))
        }
        if let m = endMiles { u = max(u, (odometer - term.startMiles) / (m - term.startMiles)) }
        return min(max(u, 0), 1)
    }
    var remainingText: String {
        if isExpired { return "Ended" }
        var parts: [String] = []
        if let m = endMiles { parts.append("\(Fmt.number(m - odometer)) mi left") }
        if let d = endDate { parts.append("until \(Fmt.date(d))") }
        if endDate == nil, term.years > 0 { parts.append("add the in-service date to track time") }
        return parts.joined(separator: " · ")
    }
}
