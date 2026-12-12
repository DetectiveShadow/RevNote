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
}
