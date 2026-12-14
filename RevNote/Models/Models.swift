import Foundation
import SwiftData

// CloudKit-compatible SwiftData models: every attribute has a default,
// every relationship is optional and has an inverse, no unique constraints.

@Model
final class Vehicle {
    var id: UUID = UUID()
    var name: String = ""
    var kindRaw: String = VehicleKind.car.rawValue
    var make: String = ""
    var model: String = ""
    var year: Int = 2020
    var vin: String = ""
    var plate: String = ""
    /// When the registration (plates) expires. Month and year are what matter.
    var registrationExpires: Date?
    var color: String = ""
    var odometer: Double = 0
    var distanceUnitRaw: String = DistanceUnit.miles.rawValue
    var currencyCode: String = "USD"
    @Attribute(.externalStorage) var photoData: Data?
    var isRetired: Bool = false
    var purchaseDate: Date?
    var purchasePrice: Double = 0
    /// Odometer when you bought it (0 = not recorded). Used for "driven since purchase".
    var purchaseOdometer: Double = 0
    // Spec sheet
    var engine: String = ""
    var tireSize: String = ""
    var tirePressure: String = ""
    var oilType: String = ""
    var specNotes: String = ""
    var createdAt: Date = Date()
    /// Trim or package, e.g. "Rubicon 4xe" or "SE". Used to match a factory service plan.
    var trim: String = ""
    /// The factory plan this vehicle follows (see FactoryCatalog); empty when none matches.
    var factoryProfileID: String = ""
    /// Warranty start ("in-service") date. Falls back to the purchase date.
    var inServiceDate: Date?
    /// Extended warranty (service contract), counted from the in-service date. 0 = no limit of that kind;
    /// both 0 = no extended warranty. Miles count from extendedWarrantyStartMiles.
    var extendedWarrantyYears: Int = 0
    var extendedWarrantyMiles: Double = 0
    /// Provider, contract number, phone.
    var extendedWarrantyNotes: String = ""
    /// nil = not recorded; 0 = no deductible.
    var extendedWarrantyDeductible: Double?
    /// Set when the plan counts from the day it was bought instead of from when the vehicle was new.
    var extendedWarrantyStart: Date?
    var extendedWarrantyStartMiles: Double = 0
    /// Off-road, towing or other severe use: adds the factory's severe-condition items.
    var severeService: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \ServiceRecord.vehicle) var services: [ServiceRecord]? = []
    @Relationship(deleteRule: .cascade, inverse: \FuelLog.vehicle) var fuelLogs: [FuelLog]? = []
    @Relationship(deleteRule: .cascade, inverse: \Expense.vehicle) var expenses: [Expense]? = []
    @Relationship(deleteRule: .cascade, inverse: \MaintenanceSchedule.vehicle) var schedules: [MaintenanceSchedule]? = []
    @Relationship(deleteRule: .cascade, inverse: \VehicleDocument.vehicle) var documents: [VehicleDocument]? = []
    @Relationship(deleteRule: .cascade, inverse: \OdometerReading.vehicle) var odometerReadings: [OdometerReading]? = []
    @Relationship(deleteRule: .cascade, inverse: \Appointment.vehicle) var appointments: [Appointment]? = []

    init(name: String = "", kind: VehicleKind = .car) {
        self.name = name
        self.kindRaw = kind.rawValue
        self.currencyCode = Locale.current.currency?.identifier ?? "USD"
        if Locale.current.measurementSystem != .us { distanceUnitRaw = DistanceUnit.kilometers.rawValue }
    }

    var kind: VehicleKind {
        get { VehicleKind(rawValue: kindRaw) ?? .car }
        set { kindRaw = newValue.rawValue }
    }
    var distanceUnit: DistanceUnit {
        get { DistanceUnit(rawValue: distanceUnitRaw) ?? .miles }
        set { distanceUnitRaw = newValue.rawValue }
    }
    /// The nickname, or "Year Make Model Trim" until one is given.
    var displayName: String {
        if !name.isEmpty { return name }
        let s = subtitle
        return s.isEmpty ? "Vehicle" : s
    }
    /// Registration expiry: the vehicle's own date, else the newest registration document's.
    var registrationExpiry: Date? {
        registrationExpires ?? (documents ?? []).filter { $0.type == .registration }.compactMap(\.expiryDate).max()
    }
    /// "Year Make Model Trim".
    var subtitle: String { [year > 0 ? String(year) : "", make, model, trim].filter { !$0.isEmpty }.joined(separator: " ") }

    var allServices: [ServiceRecord] { services ?? [] }
    var allFuel: [FuelLog] { fuelLogs ?? [] }
    var allExpenses: [Expense] { expenses ?? [] }
    var allSchedules: [MaintenanceSchedule] { schedules ?? [] }
    var allDocuments: [VehicleDocument] { documents ?? [] }
    var allAppointments: [Appointment] { appointments ?? [] }
    var warrantyStart: Date? { inServiceDate ?? purchaseDate }
    var extendedWarranty: WarrantyTerm? {
        guard extendedWarrantyYears > 0 || extendedWarrantyMiles > 0 else { return nil }
        return WarrantyTerm(name: "Extended warranty", years: extendedWarrantyYears, miles: extendedWarrantyMiles,
                            covers: extendedWarrantyNotes.isEmpty ? "See your contract for what's covered." : extendedWarrantyNotes,
                            startDate: extendedWarrantyStart, startMiles: extendedWarrantyStartMiles,
                            deductible: extendedWarrantyDeductible.map { $0 > 0 ? "\(Fmt.money($0, currencyCode)) deductible" : "No deductible" })
    }
    /// All coverage to track: the extended warranty first, then the factory's.
    var warrantyTerms: [WarrantyTerm] {
        [extendedWarranty].compactMap { $0 } + (FactoryCatalog.profile(for: self)?.warranties ?? [])
    }

    /// Raises the odometer if the new reading is higher and records history.
    /// Miles (or km) driven since you bought it, when the purchase mileage is known.
    var drivenSincePurchase: Double? {
        purchaseOdometer > 0 && odometer >= purchaseOdometer ? odometer - purchaseOdometer : nil
    }

    /// Adds a past reading (e.g. the purchase mileage) to the history without touching the current odometer.
    func addHistoricReading(_ value: Double, date: Date, in context: ModelContext) {
        guard value > 0 else { return }
        let existing = (odometerReadings ?? []).first { $0.source == "Purchase" }
        if let existing { existing.value = value; existing.date = date; return }
        let reading = OdometerReading(date: date, value: value, source: "Purchase")
        reading.vehicle = self
        context.insert(reading)
    }

    func recordOdometer(_ value: Double, date: Date = .now, source: String, in context: ModelContext) {
        guard value > 0 else { return }
        let reading = OdometerReading(date: date, value: value, source: source)
        reading.vehicle = self
        context.insert(reading)
        if value > odometer { odometer = value }
    }
}

@Model
final class ServiceRecord {
    var id: UUID = UUID()
    var date: Date = Date()
    var categoryRaw: String = ServiceCategory.oilChange.rawValue
    var title: String = ""
    var odometer: Double = 0
    /// Labor / other cost entered by the user (parts are added on top).
    var cost: Double = 0
    /// Company that did the work (e.g. a dealer group or chain).
    var vendor: String = ""
    /// The specific shop or location, and its address.
    var shopName: String = ""
    var shopAddress: String = ""
    var latitude: Double = 0
    var longitude: Double = 0
    var notes: String = ""
    var isDIY: Bool = false
    var vehicle: Vehicle?
    @Relationship(deleteRule: .cascade, inverse: \Attachment.service) var attachments: [Attachment]? = []
    @Relationship(deleteRule: .cascade, inverse: \PartUsage.service) var partUsages: [PartUsage]? = []

    init(date: Date = .now, category: ServiceCategory = .oilChange) {
        self.date = date
        self.categoryRaw = category.rawValue
    }
    var category: ServiceCategory {
        get { ServiceCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
    var partsCost: Double { (partUsages ?? []).reduce(0) { $0 + $1.quantity * $1.unitCost } }
    var totalCost: Double { cost + partsCost }
    var displayTitle: String { title.isEmpty ? category.label : title }
}

@Model
final class FuelLog {
    var id: UUID = UUID()
    var date: Date = Date()
    var odometer: Double = 0
    var volume: Double = 0
    var pricePerUnit: Double = 0
    var totalCost: Double = 0
    var fuelTypeRaw: String = FuelType.gasoline.rawValue
    /// Octane or diesel grade ("87", "91", "E85", "D2"…); empty when not recorded.
    var gradeRaw: String = ""
    var isFullTank: Bool = true
    /// The previous fill-up was not logged; efficiency is not computed across this gap.
    var missedPrevious: Bool = false
    var station: String = ""
    var stationAddress: String = ""
    var latitude: Double = 0
    var longitude: Double = 0
    var notes: String = ""
    var vehicle: Vehicle?
    @Relationship(deleteRule: .cascade, inverse: \Attachment.fuel) var attachments: [Attachment]? = []

    init(date: Date = .now) { self.date = date }
    var fuelType: FuelType {
        get { FuelType(rawValue: fuelTypeRaw) ?? .gasoline }
        set { fuelTypeRaw = newValue.rawValue }
    }
    var grade: FuelGrade {
        get { FuelGrade(rawValue: gradeRaw) ?? .none }
        set { gradeRaw = newValue.rawValue }
    }
}

@Model
final class Expense {
    var id: UUID = UUID()
    var date: Date = Date()
    var categoryRaw: String = ExpenseCategory.other.rawValue
    var title: String = ""
    var amount: Double = 0
    var vendor: String = ""
    var vendorAddress: String = ""
    var latitude: Double = 0
    var longitude: Double = 0
    var notes: String = ""
    var odometer: Double = 0
    var vehicle: Vehicle?
    @Relationship(deleteRule: .cascade, inverse: \Attachment.expense) var attachments: [Attachment]? = []

    init(date: Date = .now, category: ExpenseCategory = .other) {
        self.date = date
        self.categoryRaw = category.rawValue
    }
    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
    var displayTitle: String { title.isEmpty ? category.label : title }
}

@Model
final class ExpensePreset {
    var id: UUID = UUID()
    var name: String = ""
    var categoryRaw: String = ExpenseCategory.other.rawValue
    var amount: Double = 0
    init(name: String = "", category: ExpenseCategory = .other, amount: Double = 0) {
        self.name = name
        self.categoryRaw = category.rawValue
        self.amount = amount
    }
    var category: ExpenseCategory { ExpenseCategory(rawValue: categoryRaw) ?? .other }
}

@Model
final class Part {
    var id: UUID = UUID()
    var name: String = ""
    var partNumber: String = ""
    var brand: String = ""
    var quantity: Double = 0
    var unitCost: Double = 0
    var purchaseDate: Date = Date()
    var vendor: String = ""
    var notes: String = ""
    @Relationship(deleteRule: .nullify, inverse: \PartUsage.part) var usages: [PartUsage]? = []
    init(name: String = "") { self.name = name }
}

@Model
final class PartUsage {
    var id: UUID = UUID()
    var quantity: Double = 1
    var unitCost: Double = 0
    var partName: String = ""
    var part: Part?
    var service: ServiceRecord?
    init(part: Part, quantity: Double) {
        self.part = part
        self.partName = part.name
        self.quantity = quantity
        self.unitCost = part.unitCost
    }
}

@Model
final class MaintenanceSchedule {
    var id: UUID = UUID()
    var title: String = ""
    var categoryRaw: String = ServiceCategory.oilChange.rawValue
    var intervalMonths: Int = 0
    var intervalDistance: Double = 0
    var lastDoneDate: Date = Date()
    var lastDoneOdometer: Double = 0
    var notifyEnabled: Bool = true
    /// Odometer target we already alerted for, so the mileage alert fires once.
    var mileageAlertSentFor: Double = 0
    var notes: String = ""
    var vehicle: Vehicle?

    init(title: String = "", category: ServiceCategory = .oilChange) {
        self.title = title
        self.categoryRaw = category.rawValue
    }
    var category: ServiceCategory {
        get { ServiceCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
    var nextDate: Date? {
        intervalMonths > 0 ? Calendar.current.date(byAdding: .month, value: intervalMonths, to: lastDoneDate) : nil
    }
    var nextOdometer: Double? { intervalDistance > 0 ? lastDoneOdometer + intervalDistance : nil }

    enum Status: Int, Comparable { case overdue = 0, dueSoon = 1, ok = 2
        static func < (a: Status, b: Status) -> Bool { a.rawValue < b.rawValue }
    }
    var status: Status {
        let odo = vehicle?.odometer ?? 0
        var result = Status.ok
        if let d = nextDate {
            if d < .now { return .overdue }
            if d < Calendar.current.date(byAdding: .day, value: 30, to: .now)! { result = .dueSoon }
        }
        if let n = nextOdometer {
            if odo >= n { return .overdue }
            if odo >= n - max(500, intervalDistance * 0.1) { result = .dueSoon }
        }
        return result
    }
    /// 0...1 progress through the interval (largest of time and distance).
    var progress: Double {
        var p = 0.0
        if let d = nextDate {
            let total = d.timeIntervalSince(lastDoneDate)
            if total > 0 { p = max(p, Date.now.timeIntervalSince(lastDoneDate) / total) }
        }
        if intervalDistance > 0, let odo = vehicle?.odometer {
            p = max(p, (odo - lastDoneOdometer) / intervalDistance)
        }
        return min(max(p, 0), 1)
    }
    func markDone(date: Date, odometer: Double) {
        lastDoneDate = date
        lastDoneOdometer = odometer
        mileageAlertSentFor = 0
    }
}

@Model
final class VehicleDocument {
    var id: UUID = UUID()
    var title: String = ""
    var typeRaw: String = DocumentType.other.rawValue
    var expiryDate: Date?
    var remindBeforeExpiry: Bool = true
    var notes: String = ""
    var createdAt: Date = Date()
    // Insurance card fields
    var insurer: String = ""
    var policyNumber: String = ""
    var effectiveDate: Date?
    var claimsPhone: String = ""
    /// Where a downloaded manual came from.
    var sourceURL: String = ""
    var vehicle: Vehicle?
    @Relationship(deleteRule: .cascade, inverse: \Attachment.document) var attachments: [Attachment]? = []
    init(title: String = "", type: DocumentType = .other) {
        self.title = title
        self.typeRaw = type.rawValue
    }
    var type: DocumentType {
        get { DocumentType(rawValue: typeRaw) ?? .other }
        set { typeRaw = newValue.rawValue }
    }
}

@Model
final class Attachment {
    var id: UUID = UUID()
    var filename: String = ""
    var contentType: String = "image/jpeg"
    @Attribute(.externalStorage) var data: Data?
    var createdAt: Date = Date()
    var service: ServiceRecord?
    var fuel: FuelLog?
    var expense: Expense?
    var document: VehicleDocument?
    init(filename: String, contentType: String, data: Data) {
        self.filename = filename
        self.contentType = contentType
        self.data = data
    }
    var isPDF: Bool { contentType == "application/pdf" }
}

@Model
final class OdometerReading {
    var id: UUID = UUID()
    var date: Date = Date()
    var value: Double = 0
    var source: String = "Manual"
    var vehicle: Vehicle?
    init(date: Date, value: Double, source: String) {
        self.date = date
        self.value = value
        self.source = source
    }
}

/// A booked shop or dealer visit. Shows on the dashboard and sends reminders.
@Model
final class Appointment {
    var id: UUID = UUID()
    var date: Date = Date()
    var title: String = ""
    var categoryRaw: String = ServiceCategory.inspection.rawValue
    var shop: String = ""
    var address: String = ""
    var phone: String = ""
    var notes: String = ""
    /// Minutes before the appointment for the second reminder (the first is the day before).
    var remindMinutesBefore: Int = 60
    var notify: Bool = true
    var isCompleted: Bool = false
    var createdAt: Date = Date()
    var vehicle: Vehicle?

    init(date: Date = .now, category: ServiceCategory = .inspection) {
        self.date = date
        self.categoryRaw = category.rawValue
    }
    var category: ServiceCategory {
        get { ServiceCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }
    var displayTitle: String { title.isEmpty ? category.label : title }
    var isUpcoming: Bool { !isCompleted && date > Date.now.addingTimeInterval(-3 * 3600) }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        Vehicle.self, ServiceRecord.self, FuelLog.self, Expense.self, ExpensePreset.self,
        Part.self, PartUsage.self, MaintenanceSchedule.self, VehicleDocument.self,
        Attachment.self, OdometerReading.self, Appointment.self,
    ]
}

// MARK: - Current and past insurance

extension Vehicle {
    /// Insurance cards, the policy that starts latest first.
    var insuranceCards: [VehicleDocument] {
        allDocuments.filter { $0.type == .insurance }.sorted { $0.insuranceStart > $1.insuranceStart }
    }
    /// Documents whose expiration still matters: a replaced insurance card's doesn't.
    var documentsToWatch: [VehicleDocument] { allDocuments.filter { !$0.isReplacedInsurance } }
}

extension VehicleDocument {
    var insuranceStart: Date { effectiveDate ?? createdAt }
    /// True once the vehicle has a card for a policy that starts later, so this one's expiration needs no alert.
    var isReplacedInsurance: Bool {
        guard type == .insurance, let newest = vehicle?.insuranceCards.first else { return false }
        return newest.id != id && newest.insuranceStart > insuranceStart
    }
    /// Replaced, and the newer policy has already started.
    var isPastInsurance: Bool {
        guard type == .insurance, let cards = vehicle?.insuranceCards else { return false }
        return cards.contains { $0.insuranceStart > insuranceStart && $0.insuranceStart <= .now }
    }
}
