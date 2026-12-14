import Foundation
import SwiftData

/// One-time data fixes the owner asked for, applied on the next launch and never again.
enum OwnerUpdates {
    /// Rubicon purchase: Sep 8, 2026, $32,999, 16,029 mi. The current odometer is left as it is.
    static func applyRubiconPurchase(_ context: ModelContext) {
        let key = "ownerUpdate.rubiconPurchase.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let vehicles = (try? context.fetch(FetchDescriptor<Vehicle>())) ?? []
        let jeeps = vehicles.filter {
            $0.make.localizedCaseInsensitiveContains("jeep") && $0.model.localizedCaseInsensitiveContains("wrangler") && $0.year == 2025
        }
        guard jeeps.count == 1, let v = jeeps.first, v.purchaseOdometer == 0 else { return }
        var parts = DateComponents(); parts.year = 2026; parts.month = 9; parts.day = 8; parts.hour = 12
        let date = Calendar.current.date(from: parts) ?? .now
        v.purchaseDate = date
        v.purchasePrice = 32_999
        v.purchaseOdometer = 16_029
        v.addHistoricReading(16_029, date: date, in: context)
        try? context.save()
        UserDefaults.standard.set(true, forKey: key)
    }

    /// Service types got more specific (differentials, transfer case, coolant…). Moves existing reminders
    /// to the matching new type so logging, say, "Transfer Case Fluid" resets the right reminder.
    /// The factory plan's single "axle fluid" reminders are split into front and rear.
    static func refineScheduleCategories(_ context: ModelContext) {
        let key = "ownerUpdate.refineScheduleCategories.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for s in (try? context.fetch(FetchDescriptor<MaintenanceSchedule>())) ?? []
        where [.fluids, .other, .filters, .inspection].contains(s.category) {
            let t = s.title.lowercased()
            if t == "inspect axle fluid" || t == "change axle fluid" {
                let verb = t.hasPrefix("inspect") ? "Inspect" : "Change"
                s.title = "\(verb) Rear Axle Fluid"; s.category = .rearDifferential
                let front = MaintenanceSchedule(title: "\(verb) Front Axle Fluid", category: .frontDifferential)
                front.intervalMonths = s.intervalMonths; front.intervalDistance = s.intervalDistance
                front.lastDoneDate = s.lastDoneDate; front.lastDoneOdometer = s.lastDoneOdometer
                front.notifyEnabled = s.notifyEnabled; front.notes = s.notes
                context.insert(front); front.vehicle = s.vehicle
            } else if t.contains("transfer case") { s.category = .transferCase }
            else if t.contains("front diff") || t.contains("front axle") { s.category = .frontDifferential }
            else if t.contains("rear diff") || t.contains("rear axle") { s.category = .rearDifferential }
            else if t.contains("transmission") { s.category = .transmissionFluid }
            else if t.contains("coolant") { s.category = .coolant }
            else if t.contains("spark plug") { s.category = .sparkPlugs }
            else if t.contains("brake fluid") { s.category = .brakeFluid }
            else if t.contains("serpentine") || t.contains("drive belt") { s.category = .serpentineBelt }
            else if t.contains("u-joint") || t.contains("u joint") { s.category = .uJoints }
            else if t.contains("alignment") { s.category = .alignment }
        }
        try? context.save()
        UserDefaults.standard.set(true, forKey: key)
    }

    /// Vehicles added before RevNote recognized their spelling (e.g. "Rav 4 Hybrid") get their factory plan now.
    static func applyMissingFactoryPlans(_ context: ModelContext) {
        for v in (try? context.fetch(FetchDescriptor<Vehicle>())) ?? []
        where v.factoryProfileID.isEmpty && v.allSchedules.isEmpty && !v.isRetired {
            if let p = FactoryCatalog.profile(for: v) { FactoryPlanner.apply(p, to: v, context: context) }
        }
        try? context.save()
    }

    /// Saves the RAV4 Hybrid's guides (and the owner's manual its VIN picks) into Docs once, for offline use.
    /// Tries again on the next launch if a download fails.
    @MainActor static func downloadRAV4Guides(_ context: ModelContext) async {
        let key = "ownerUpdate.rav4Guides.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let profile = FactoryCatalog.rav4Hybrid2024
        let vehicles = ((try? context.fetch(FetchDescriptor<Vehicle>())) ?? []).filter { $0.factoryProfileID == profile.id }
        guard !vehicles.isEmpty else { return }
        let downloads = ManualDownloads()
        for v in vehicles {
            let pick = profile.manual(forVIN: v.vin)
            for m in profile.manuals where (m == pick || !m.isOwnersManual) && !v.allDocuments.contains(where: { $0.sourceURL == m.url }) {
                await downloads.download(m, for: v, context: context)
            }
        }
        if downloads.errors.isEmpty { UserDefaults.standard.set(true, forKey: key) }
    }

    /// Launch option `-extendedWarranty <factory plan id>:<years>:<miles>`, so personal terms never live in the code.
    static func applyExtendedWarrantyArgument(_ args: [String], _ context: ModelContext) {
        guard let i = args.firstIndex(of: "-extendedWarranty"), args.indices.contains(i + 1) else { return }
        let parts = args[i + 1].split(separator: ":").map(String.init)
        guard parts.count == 3, let years = Int(parts[1]), let miles = Double(parts[2]) else { return }
        let matches = ((try? context.fetch(FetchDescriptor<Vehicle>())) ?? []).filter { $0.factoryProfileID == parts[0] }
        guard matches.count == 1, let v = matches.first, v.extendedWarranty == nil else { return }
        v.extendedWarrantyYears = years
        v.extendedWarrantyMiles = miles
        try? context.save()
    }
}
