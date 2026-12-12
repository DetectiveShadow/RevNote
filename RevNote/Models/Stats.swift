import Foundation
import SwiftData

/// A flattened, read-only view of any service, fuel or expense record.
struct LogEntry: Identifiable, Hashable {
    let id: PersistentIdentifier
    let kind: EntryKind
    let date: Date
    let title: String
    let category: String
    let symbol: String
    let amount: Double
    let odometer: Double
    let vendor: String
    let notes: String
    let vehicleName: String
    let vehicleID: UUID?
    let currency: String
    let distanceUnit: DistanceUnit
    let attachmentCount: Int
    var address: String = ""
}

extension ServiceRecord {
    var entry: LogEntry {
        LogEntry(id: persistentModelID, kind: .service, date: date, title: displayTitle, category: category.label,
                 symbol: category.symbol, amount: totalCost, odometer: odometer, vendor: isDIY ? ((vendor.isEmpty ? shopName : vendor).isEmpty ? "DIY" : "DIY · \(vendor.isEmpty ? shopName : vendor)") : (vendor.isEmpty ? shopName : vendor),
                 notes: notes, vehicleName: vehicle?.displayName ?? "", vehicleID: vehicle?.id,
                 currency: vehicle?.currencyCode ?? "USD", distanceUnit: vehicle?.distanceUnit ?? .miles,
                 attachmentCount: attachments?.count ?? 0, address: shopAddress)
    }
}

extension FuelLog {
    var entry: LogEntry {
        let unit = fuelType.volumeUnit(for: vehicle?.distanceUnit ?? .miles)
        return LogEntry(id: persistentModelID, kind: .fuel, date: date,
                        title: "\(Fmt.number(volume, digits: 2)) \(unit) \(fuelType == .electric ? "charge" : "fill-up")" + (grade == .none ? "" : " · \(grade.short)"),
                        category: "Fuel", symbol: fuelType == .electric ? "bolt.car.fill" : "fuelpump.fill",
                        amount: totalCost, odometer: odometer, vendor: station, notes: notes,
                        vehicleName: vehicle?.displayName ?? "", vehicleID: vehicle?.id,
                        currency: vehicle?.currencyCode ?? "USD", distanceUnit: vehicle?.distanceUnit ?? .miles,
                        attachmentCount: attachments?.count ?? 0, address: stationAddress)
    }
}

extension Expense {
    var entry: LogEntry {
        LogEntry(id: persistentModelID, kind: .expense, date: date, title: displayTitle, category: category.label,
                 symbol: category.symbol, amount: amount, odometer: odometer, vendor: vendor, notes: notes,
                 vehicleName: vehicle?.displayName ?? "", vehicleID: vehicle?.id,
                 currency: vehicle?.currencyCode ?? "USD", distanceUnit: vehicle?.distanceUnit ?? .miles,
                 attachmentCount: attachments?.count ?? 0, address: vendorAddress)
    }
}

extension Vehicle {
    func entries(from start: Date = .distantPast, to end: Date = .distantFuture) -> [LogEntry] {
        let all = allServices.map(\.entry) + allFuel.map(\.entry) + allExpenses.map(\.entry)
        return all.filter { $0.date >= start && $0.date <= end }.sorted { $0.date > $1.date }
    }
}

/// One efficiency data point between two full fill-ups.
struct EfficiencyPoint: Identifiable {
    let id = UUID()
    let date: Date
    /// Distance per unit (mpg, km/L, mi/kWh, km/kWh).
    let distancePerUnit: Double
    let distance: Double
    let volume: Double
}

struct FuelStats {
    let points: [EfficiencyPoint]
    let totalDistance: Double
    let totalVolume: Double
    let totalCost: Double
    let unit: DistanceUnit
    let isElectric: Bool

    /// Average distance per volume unit across all measured intervals.
    var average: Double? { totalVolume > 0 && totalDistance > 0 ? totalDistance / totalVolume : nil }

    func label(for value: Double) -> String {
        if isElectric {
            return "\(Fmt.number(value, digits: 2)) \(unit.abbr)/kWh"
        }
        if unit == .miles { return "\(Fmt.number(value, digits: 1)) mpg" }
        return "\(Fmt.number(100 / value, digits: 1)) L/100km"
    }
    var averageLabel: String { average.map(label(for:)) ?? "—" }

    /// Computes efficiency between consecutive full fill-ups. Partial fills are
    /// accumulated into the next full fill; a "missed previous" flag restarts the chain.
    static func compute(_ logs: [FuelLog], unit: DistanceUnit) -> FuelStats {
        // A fill-up without an odometer reading can't measure distance, so it's left out of economy
        // (its cost still counts toward spending).
        let sorted = logs.filter { $0.odometer > 0 }.sorted { $0.odometer < $1.odometer }
        var points: [EfficiencyPoint] = []
        var lastFullOdo: Double?
        var pendingVolume = 0.0
        var dist = 0.0, vol = 0.0
        for log in sorted {
            if log.missedPrevious { lastFullOdo = nil; pendingVolume = 0 }
            pendingVolume += log.volume
            if log.isFullTank {
                if let start = lastFullOdo, log.odometer > start, pendingVolume > 0 {
                    let d = log.odometer - start
                    points.append(EfficiencyPoint(date: log.date, distancePerUnit: d / pendingVolume, distance: d, volume: pendingVolume))
                    dist += d
                    vol += pendingVolume
                }
                lastFullOdo = log.odometer
                pendingVolume = 0
            }
        }
        let electric = !logs.isEmpty && logs.allSatisfy { $0.fuelType == .electric }
        return FuelStats(points: points, totalDistance: dist, totalVolume: vol,
                         totalCost: logs.reduce(0) { $0 + $1.totalCost }, unit: unit, isElectric: electric)
    }
}

struct VehicleSummary {
    let totalCost: Double
    let serviceCost: Double
    let fuelCost: Double
    let expenseCost: Double
    let distanceDriven: Double
    var costPerDistance: Double? { distanceDriven > 0 ? totalCost / distanceDriven : nil }

    static func make(_ v: Vehicle, from start: Date = .distantPast, to end: Date = .distantFuture) -> VehicleSummary {
        let inRange: (Date) -> Bool = { $0 >= start && $0 <= end }
        let s = v.allServices.filter { inRange($0.date) }.reduce(0) { $0 + $1.totalCost }
        let f = v.allFuel.filter { inRange($0.date) }.reduce(0) { $0 + $1.totalCost }
        let e = v.allExpenses.filter { inRange($0.date) }.reduce(0) { $0 + $1.amount }
        let odos = (v.odometerReadings ?? []).filter { inRange($0.date) }.map(\.value)
            + v.entries(from: start, to: end).map(\.odometer).filter { $0 > 0 }
        let driven = (odos.max() ?? 0) - (odos.min() ?? 0)
        return VehicleSummary(totalCost: s + f + e, serviceCost: s, fuelCost: f, expenseCost: e, distanceDriven: driven)
    }
}

enum Fmt {
    static func money(_ v: Double, _ code: String = "USD") -> String {
        v.formatted(.currency(code: code))
    }
    static func number(_ v: Double, digits: Int = 0) -> String {
        v.formatted(.number.precision(.fractionLength(0...digits)))
    }
    static func distance(_ v: Double, _ unit: DistanceUnit) -> String {
        "\(v.formatted(.number.precision(.fractionLength(0)))) \(unit.abbr)"
    }
    static func date(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .omitted) }
    static func month(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).year(.twoDigits)) }
}

extension Date {
    var startOfMonth: Date { Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: self))! }
}
