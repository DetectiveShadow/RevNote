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
}
