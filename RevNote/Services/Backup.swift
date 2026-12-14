import Foundation
import SwiftData

/// Full JSON backup of every record, attachments included (base64 via Data's Codable).
struct BackupFile: Codable {
    var format = "revnote-backup"
    var version = 1
    var createdAt = Date.now
    var vehicles: [VehicleDTO]
    var parts: [PartDTO]
    var presets: [PresetDTO]

    struct AttachmentDTO: Codable { var filename: String; var contentType: String; var data: Data; var createdAt: Date }
    struct PartUsageDTO: Codable { var partID: UUID?; var partName: String; var quantity: Double; var unitCost: Double }
    struct ServiceDTO: Codable {
        var id: UUID; var date: Date; var category: String; var title: String; var odometer: Double; var cost: Double
        var vendor: String; var notes: String; var isDIY: Bool; var attachments: [AttachmentDTO]; var parts: [PartUsageDTO]
        var shopName: String?; var shopAddress: String?; var latitude: Double?; var longitude: Double?
    }
    struct FuelDTO: Codable {
        var id: UUID; var date: Date; var odometer: Double; var volume: Double; var pricePerUnit: Double; var totalCost: Double
        var fuelType: String; var grade: String?; var isFullTank: Bool; var missedPrevious: Bool; var station: String; var notes: String
        var attachments: [AttachmentDTO]
        var stationAddress: String?; var latitude: Double?; var longitude: Double?
    }
    struct ExpenseDTO: Codable {
        var id: UUID; var date: Date; var category: String; var title: String; var amount: Double; var vendor: String
        var notes: String; var odometer: Double; var attachments: [AttachmentDTO]
        var vendorAddress: String?; var latitude: Double?; var longitude: Double?
    }
    // Fields added after version 1 are optional so older backups still restore.
    struct AppointmentDTO: Codable {
        var id: UUID; var date: Date; var title: String; var category: String; var shop: String; var address: String
        var phone: String; var notes: String; var remindMinutesBefore: Int; var notify: Bool; var isCompleted: Bool; var createdAt: Date
    }
    struct ScheduleDTO: Codable {
        var id: UUID; var title: String; var category: String; var intervalMonths: Int; var intervalDistance: Double
        var lastDoneDate: Date; var lastDoneOdometer: Double; var notifyEnabled: Bool; var notes: String
    }
    struct DocumentDTO: Codable {
        var id: UUID; var title: String; var type: String; var expiryDate: Date?; var remind: Bool; var notes: String
        var createdAt: Date; var attachments: [AttachmentDTO]
        var insurer: String?; var policyNumber: String?; var effectiveDate: Date?; var claimsPhone: String?; var sourceURL: String?
    }
    struct OdometerDTO: Codable { var date: Date; var value: Double; var source: String }
    struct VehicleDTO: Codable {
        var id: UUID; var name: String; var kind: String; var make: String; var model: String; var year: Int
        var vin: String; var plate: String; var color: String; var odometer: Double; var distanceUnit: String
        var currencyCode: String; var photo: Data?; var isRetired: Bool; var purchaseDate: Date?; var purchasePrice: Double
        var engine: String; var tireSize: String; var tirePressure: String; var oilType: String; var specNotes: String
        var createdAt: Date
        var services: [ServiceDTO]; var fuel: [FuelDTO]; var expenses: [ExpenseDTO]; var schedules: [ScheduleDTO]
        var documents: [DocumentDTO]; var odometerReadings: [OdometerDTO]
        var trim: String?; var factoryProfileID: String?; var inServiceDate: Date?; var severeService: Bool?; var registrationExpires: Date?; var purchaseOdometer: Double?
        var extendedWarrantyYears: Int?; var extendedWarrantyMiles: Double?; var extendedWarrantyNotes: String?
        var extendedWarrantyDeductible: Double?; var extendedWarrantyStart: Date?; var extendedWarrantyStartMiles: Double?
        var appointments: [AppointmentDTO]?
    }
    struct PartDTO: Codable {
        var id: UUID; var name: String; var partNumber: String; var brand: String; var quantity: Double; var unitCost: Double
        var purchaseDate: Date; var vendor: String; var notes: String
    }
    struct PresetDTO: Codable { var name: String; var category: String; var amount: Double }
}

enum BackupService {
    private static func atts(_ a: [Attachment]?) -> [BackupFile.AttachmentDTO] {
        (a ?? []).map { .init(filename: $0.filename, contentType: $0.contentType, data: $0.data ?? Data(), createdAt: $0.createdAt) }
    }

    static func export(_ context: ModelContext) throws -> Data {
        let vehicles = try context.fetch(FetchDescriptor<Vehicle>())
        let parts = try context.fetch(FetchDescriptor<Part>())
        let presets = try context.fetch(FetchDescriptor<ExpensePreset>())
        let file = BackupFile(
            vehicles: vehicles.map { v in
                BackupFile.VehicleDTO(
                    id: v.id, name: v.name, kind: v.kindRaw, make: v.make, model: v.model, year: v.year, vin: v.vin,
                    plate: v.plate, color: v.color, odometer: v.odometer, distanceUnit: v.distanceUnitRaw,
                    currencyCode: v.currencyCode, photo: v.photoData, isRetired: v.isRetired, purchaseDate: v.purchaseDate,
                    purchasePrice: v.purchasePrice, engine: v.engine, tireSize: v.tireSize, tirePressure: v.tirePressure,
                    oilType: v.oilType, specNotes: v.specNotes, createdAt: v.createdAt,
                    services: v.allServices.map { s in
                        .init(id: s.id, date: s.date, category: s.categoryRaw, title: s.title, odometer: s.odometer, cost: s.cost,
                              vendor: s.vendor, notes: s.notes, isDIY: s.isDIY, attachments: atts(s.attachments),
                              parts: (s.partUsages ?? []).map { .init(partID: $0.part?.id, partName: $0.partName, quantity: $0.quantity, unitCost: $0.unitCost) },
                              shopName: s.shopName, shopAddress: s.shopAddress, latitude: s.latitude, longitude: s.longitude)
                    },
                    fuel: v.allFuel.map { f in
                        .init(id: f.id, date: f.date, odometer: f.odometer, volume: f.volume, pricePerUnit: f.pricePerUnit,
                              totalCost: f.totalCost, fuelType: f.fuelTypeRaw, grade: f.gradeRaw, isFullTank: f.isFullTank,
                              missedPrevious: f.missedPrevious, station: f.station, notes: f.notes, attachments: atts(f.attachments),
                              stationAddress: f.stationAddress, latitude: f.latitude, longitude: f.longitude)
                    },
                    expenses: v.allExpenses.map { e in
                        .init(id: e.id, date: e.date, category: e.categoryRaw, title: e.title, amount: e.amount, vendor: e.vendor,
                              notes: e.notes, odometer: e.odometer, attachments: atts(e.attachments),
                              vendorAddress: e.vendorAddress, latitude: e.latitude, longitude: e.longitude)
                    },
                    schedules: v.allSchedules.map { s in
                        .init(id: s.id, title: s.title, category: s.categoryRaw, intervalMonths: s.intervalMonths,
                              intervalDistance: s.intervalDistance, lastDoneDate: s.lastDoneDate,
                              lastDoneOdometer: s.lastDoneOdometer, notifyEnabled: s.notifyEnabled, notes: s.notes)
                    },
                    // Downloaded factory manuals are left out: they're large and one tap re-downloads them.
                    documents: v.allDocuments.filter { $0.sourceURL.isEmpty }.map { d in
                        .init(id: d.id, title: d.title, type: d.typeRaw, expiryDate: d.expiryDate, remind: d.remindBeforeExpiry,
                              notes: d.notes, createdAt: d.createdAt, attachments: atts(d.attachments),
                              insurer: d.insurer, policyNumber: d.policyNumber, effectiveDate: d.effectiveDate,
                              claimsPhone: d.claimsPhone, sourceURL: d.sourceURL)
                    },
                    odometerReadings: (v.odometerReadings ?? []).map { .init(date: $0.date, value: $0.value, source: $0.source) },
                    trim: v.trim, factoryProfileID: v.factoryProfileID, inServiceDate: v.inServiceDate, severeService: v.severeService, registrationExpires: v.registrationExpires, purchaseOdometer: v.purchaseOdometer,
                    extendedWarrantyYears: v.extendedWarrantyYears, extendedWarrantyMiles: v.extendedWarrantyMiles, extendedWarrantyNotes: v.extendedWarrantyNotes,
                    extendedWarrantyDeductible: v.extendedWarrantyDeductible, extendedWarrantyStart: v.extendedWarrantyStart, extendedWarrantyStartMiles: v.extendedWarrantyStartMiles,
                    appointments: v.allAppointments.map { a in
                        .init(id: a.id, date: a.date, title: a.title, category: a.categoryRaw, shop: a.shop, address: a.address,
                              phone: a.phone, notes: a.notes, remindMinutesBefore: a.remindMinutesBefore, notify: a.notify,
                              isCompleted: a.isCompleted, createdAt: a.createdAt)
                    }
                )
            },
            parts: parts.map { .init(id: $0.id, name: $0.name, partNumber: $0.partNumber, brand: $0.brand, quantity: $0.quantity,
                                     unitCost: $0.unitCost, purchaseDate: $0.purchaseDate, vendor: $0.vendor, notes: $0.notes) },
            presets: presets.map { .init(name: $0.name, category: $0.categoryRaw, amount: $0.amount) }
        )
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        return try enc.encode(file)
    }

    /// Restores a backup. With `replace`, existing data is deleted first; otherwise records are merged
    /// (vehicles whose id already exists are skipped).
    @discardableResult
    static func restore(_ data: Data, into context: ModelContext, replace: Bool) throws -> Int {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let file = try dec.decode(BackupFile.self, from: data)
        guard file.format == "revnote-backup" else { throw CocoaError(.fileReadCorruptFile) }
        if replace { SampleData.deleteAll(context) }

        let existingVehicleIDs = Set(((try? context.fetch(FetchDescriptor<Vehicle>())) ?? []).map(\.id))
        var partsByID: [UUID: Part] = [:]
        for p in (try? context.fetch(FetchDescriptor<Part>())) ?? [] { partsByID[p.id] = p }
        for dto in file.parts where partsByID[dto.id] == nil {
            let p = Part(name: dto.name)
            p.id = dto.id; p.partNumber = dto.partNumber; p.brand = dto.brand; p.quantity = dto.quantity
            p.unitCost = dto.unitCost; p.purchaseDate = dto.purchaseDate; p.vendor = dto.vendor; p.notes = dto.notes
            context.insert(p)
            partsByID[p.id] = p
        }
        if replace || ((try? context.fetchCount(FetchDescriptor<ExpensePreset>())) ?? 0) == 0 {
            for dto in file.presets {
                context.insert(ExpensePreset(name: dto.name, category: ExpenseCategory(rawValue: dto.category) ?? .other, amount: dto.amount))
            }
        }

        func makeAtts(_ list: [BackupFile.AttachmentDTO], link: (Attachment) -> Void) {
            for a in list {
                let att = Attachment(filename: a.filename, contentType: a.contentType, data: a.data)
                att.createdAt = a.createdAt
                context.insert(att)
                link(att)
            }
        }

        var count = 0
        for dto in file.vehicles where !existingVehicleIDs.contains(dto.id) {
            let v = Vehicle()
            v.id = dto.id; v.name = dto.name; v.kindRaw = dto.kind; v.make = dto.make; v.model = dto.model; v.year = dto.year
            v.vin = dto.vin; v.plate = dto.plate; v.color = dto.color; v.odometer = dto.odometer
            v.distanceUnitRaw = dto.distanceUnit; v.currencyCode = dto.currencyCode; v.photoData = dto.photo
            v.isRetired = dto.isRetired; v.purchaseDate = dto.purchaseDate; v.purchasePrice = dto.purchasePrice
            v.engine = dto.engine; v.tireSize = dto.tireSize; v.tirePressure = dto.tirePressure; v.oilType = dto.oilType
            v.specNotes = dto.specNotes; v.createdAt = dto.createdAt
            v.trim = dto.trim ?? ""; v.factoryProfileID = dto.factoryProfileID ?? ""
            v.inServiceDate = dto.inServiceDate; v.severeService = dto.severeService ?? false; v.registrationExpires = dto.registrationExpires; v.purchaseOdometer = dto.purchaseOdometer ?? 0
            v.extendedWarrantyYears = dto.extendedWarrantyYears ?? 0; v.extendedWarrantyMiles = dto.extendedWarrantyMiles ?? 0; v.extendedWarrantyNotes = dto.extendedWarrantyNotes ?? ""
            v.extendedWarrantyDeductible = dto.extendedWarrantyDeductible; v.extendedWarrantyStart = dto.extendedWarrantyStart; v.extendedWarrantyStartMiles = dto.extendedWarrantyStartMiles ?? 0
            context.insert(v)
            for a in dto.appointments ?? [] {
                let ap = Appointment(date: a.date)
                ap.id = a.id; ap.title = a.title; ap.categoryRaw = a.category; ap.shop = a.shop; ap.address = a.address
                ap.phone = a.phone; ap.notes = a.notes; ap.remindMinutesBefore = a.remindMinutesBefore; ap.notify = a.notify
                ap.isCompleted = a.isCompleted; ap.createdAt = a.createdAt
                context.insert(ap); ap.vehicle = v
            }
            for s in dto.services {
                let r = ServiceRecord(date: s.date)
                r.id = s.id; r.categoryRaw = s.category; r.title = s.title; r.odometer = s.odometer; r.cost = s.cost
                r.vendor = s.vendor; r.notes = s.notes; r.isDIY = s.isDIY
                r.shopName = s.shopName ?? ""; r.shopAddress = s.shopAddress ?? ""
                r.latitude = s.latitude ?? 0; r.longitude = s.longitude ?? 0
                context.insert(r); r.vehicle = v
                makeAtts(s.attachments) { $0.service = r }
                for u in s.parts {
                    let part = u.partID.flatMap { partsByID[$0] } ?? {
                        let p = Part(name: u.partName); context.insert(p); return p
                    }()
                    let usage = PartUsage(part: part, quantity: u.quantity)
                    usage.unitCost = u.unitCost
                    usage.partName = u.partName
                    context.insert(usage); usage.service = r
                }
            }
            for f in dto.fuel {
                let l = FuelLog(date: f.date)
                l.id = f.id; l.odometer = f.odometer; l.volume = f.volume; l.pricePerUnit = f.pricePerUnit
                l.totalCost = f.totalCost; l.fuelTypeRaw = f.fuelType; l.gradeRaw = f.grade ?? ""; l.isFullTank = f.isFullTank
                l.missedPrevious = f.missedPrevious; l.station = f.station; l.notes = f.notes
                l.stationAddress = f.stationAddress ?? ""; l.latitude = f.latitude ?? 0; l.longitude = f.longitude ?? 0
                context.insert(l); l.vehicle = v
                makeAtts(f.attachments) { $0.fuel = l }
            }
            for e in dto.expenses {
                let x = Expense(date: e.date)
                x.id = e.id; x.categoryRaw = e.category; x.title = e.title; x.amount = e.amount; x.vendor = e.vendor
                x.notes = e.notes; x.odometer = e.odometer
                x.vendorAddress = e.vendorAddress ?? ""; x.latitude = e.latitude ?? 0; x.longitude = e.longitude ?? 0
                context.insert(x); x.vehicle = v
                makeAtts(e.attachments) { $0.expense = x }
            }
            for s in dto.schedules {
                let m = MaintenanceSchedule(title: s.title)
                m.id = s.id; m.categoryRaw = s.category; m.intervalMonths = s.intervalMonths
                m.intervalDistance = s.intervalDistance; m.lastDoneDate = s.lastDoneDate
                m.lastDoneOdometer = s.lastDoneOdometer; m.notifyEnabled = s.notifyEnabled; m.notes = s.notes
                context.insert(m); m.vehicle = v
            }
            for d in dto.documents {
                let doc = VehicleDocument(title: d.title)
                doc.id = d.id; doc.typeRaw = d.type; doc.expiryDate = d.expiryDate; doc.remindBeforeExpiry = d.remind
                doc.notes = d.notes; doc.createdAt = d.createdAt
                doc.insurer = d.insurer ?? ""; doc.policyNumber = d.policyNumber ?? ""; doc.effectiveDate = d.effectiveDate
                doc.claimsPhone = d.claimsPhone ?? ""; doc.sourceURL = d.sourceURL ?? ""
                context.insert(doc); doc.vehicle = v
                makeAtts(d.attachments) { $0.document = doc }
            }
            for o in dto.odometerReadings {
                let r = OdometerReading(date: o.date, value: o.value, source: o.source)
                context.insert(r); r.vehicle = v
            }
            count += 1
        }
        try context.save()
        return count
    }
}
