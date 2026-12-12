import Foundation

enum VehicleKind: String, CaseIterable, Codable, Identifiable {
    case car, truck, suv, motorcycle, boat, rv, equipment, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .car: "Car"
        case .truck: "Truck"
        case .suv: "SUV / Van"
        case .motorcycle: "Motorcycle"
        case .boat: "Boat"
        case .rv: "RV / Camper"
        case .equipment: "Equipment"
        case .other: "Other"
        }
    }
    var symbol: String {
        switch self {
        case .car: "car.fill"
        case .truck: "truck.pickup.side.fill"
        case .suv: "car.side.fill"
        case .motorcycle: "motorcycle"
        case .boat: "sailboat.fill"
        case .rv: "bus.fill"
        case .equipment: "wrench.and.screwdriver.fill"
        case .other: "gearshape.fill"
        }
    }
}

enum DistanceUnit: String, CaseIterable, Codable, Identifiable {
    case miles, kilometers
    var id: String { rawValue }
    var abbr: String { self == .miles ? "mi" : "km" }
    var label: String { self == .miles ? "Miles" : "Kilometers" }
}

enum FuelType: String, CaseIterable, Codable, Identifiable {
    case gasoline, diesel, electric, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .gasoline: "Gasoline"
        case .diesel: "Diesel"
        case .electric: "Electric (kWh)"
        case .other: "Other"
        }
    }
    func volumeUnit(for distance: DistanceUnit) -> String {
        if self == .electric { return "kWh" }
        return distance == .miles ? "gal" : "L"
    }
}

/// Pump grade. Stored as its raw string so new grades never break older records.
enum FuelGrade: String, CaseIterable, Codable, Identifiable {
    case none = ""
    case r85 = "85", r87 = "87", r88 = "88", r89 = "89", r90 = "90", r91 = "91", r92 = "92", r93 = "93", r94 = "94"
    case e85 = "E85"
    case diesel2 = "D2", diesel1 = "D1", b20 = "B20"
    var id: String { rawValue }

    /// Short form for chips and reports, e.g. "91".
    var short: String { self == .none ? "" : rawValue.replacingOccurrences(of: "D2", with: "Diesel #2").replacingOccurrences(of: "D1", with: "Diesel #1") }
    var label: String {
        switch self {
        case .none: "Not Set"
        case .r85: "85 (High Altitude)"
        case .r87: "87 Regular"
        case .r88: "88 Unleaded 88 (E15)"
        case .r89: "89 Mid-Grade"
        case .r90: "90 Mid-Grade"
        case .r91: "91 Premium"
        case .r92: "92 Premium"
        case .r93: "93 Premium"
        case .r94: "94 Super Premium"
        case .e85: "E85 Flex Fuel"
        case .diesel2: "Diesel #2"
        case .diesel1: "Diesel #1"
        case .b20: "Biodiesel B20"
        }
    }
    static func choices(for type: FuelType) -> [FuelGrade] {
        switch type {
        case .gasoline: [.none, .r85, .r87, .r88, .r89, .r90, .r91, .r92, .r93, .r94, .e85]
        case .diesel: [.none, .diesel2, .diesel1, .b20]
        case .electric, .other: [.none]
        }
    }
}

enum ServiceCategory: String, CaseIterable, Codable, Identifiable {
    case oilChange, tires, alignment, brakes, brakeFluid, battery, inspection
    case fluids, coolant, transmissionFluid, frontDifferential, rearDifferential, transferCase
    case filters, sparkPlugs, serpentineBelt, uJoints, wipers, repair, detailing, modification, other
    var id: String { rawValue }

    /// Types offered when adding something new. Car washes and detailing are logged as expenses
    /// (the Add Service grid links to them); `.detailing` stays so older records still read correctly.
    static func choices(including current: ServiceCategory? = nil) -> [ServiceCategory] {
        allCases.filter { $0 != .detailing || $0 == current }
    }
    var label: String {
        switch self {
        case .oilChange: "Oil Change"
        case .tires: "Tires & Rotation"
        case .alignment: "Alignment"
        case .brakes: "Brakes"
        case .brakeFluid: "Brake Fluid"
        case .battery: "Battery"
        case .inspection: "Inspection"
        case .fluids: "Other Fluids"
        case .coolant: "Coolant Flush"
        case .transmissionFluid: "Transmission Fluid"
        case .frontDifferential: "Front Differential Fluid"
        case .rearDifferential: "Rear Differential Fluid"
        case .transferCase: "Transfer Case Fluid"
        case .filters: "Filters"
        case .sparkPlugs: "Spark Plugs"
        case .serpentineBelt: "Serpentine Belt"
        case .uJoints: "U-Joint Greasing"
        case .wipers: "Wipers & Lights"
        case .repair: "Repair"
        case .detailing: "Detailing"
        case .modification: "Modification"
        case .other: "Other Service"
        }
    }
    var symbol: String {
        switch self {
        case .oilChange: "drop.fill"
        case .tires: "circle.circle"
        case .alignment: "steeringwheel"
        case .brakes: "exclamationmark.octagon"
        case .brakeFluid: "drop.circle"
        case .battery: "minus.plus.batteryblock"
        case .inspection: "checkmark.seal"
        case .fluids: "drop.triangle"
        case .coolant: "thermometer.medium"
        case .transmissionFluid: "gearshape.2"
        case .frontDifferential: "gearshape"
        case .rearDifferential: "gearshape.fill"
        case .transferCase: "gearshape.arrow.triangle.2.circlepath"
        case .filters: "aqi.medium"
        case .sparkPlugs: "bolt.fill"
        case .serpentineBelt: "arrow.triangle.2.circlepath"
        case .uJoints: "oilcan.fill"
        case .wipers: "lightbulb"
        case .repair: "wrench.adjustable"
        case .detailing: "sparkles"
        case .modification: "slider.horizontal.3"
        case .other: "wrench.and.screwdriver"
        }
    }
}

enum ExpenseCategory: String, CaseIterable, Codable, Identifiable {
    case insurance, registration, parking, tolls, wash, detailing, cleaning, storage, loan, lease, fines, accessories, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .insurance: "Insurance"
        case .registration: "Registration & Taxes"
        case .parking: "Parking"
        case .tolls: "Tolls"
        case .wash: "Car Wash"
        case .detailing: "Detailing"
        case .cleaning: "Cleaning Supplies"
        case .storage: "Storage"
        case .loan: "Loan Payment"
        case .lease: "Lease Payment"
        case .fines: "Fines & Tickets"
        case .accessories: "Accessories"
        case .other: "Other Expense"
        }
    }
    var symbol: String {
        switch self {
        case .insurance: "shield.lefthalf.filled"
        case .registration: "doc.text"
        case .parking: "parkingsign"
        case .tolls: "road.lanes"
        case .wash: "bubbles.and.sparkles"
        case .detailing: "wand.and.stars"
        case .cleaning: "sparkles"
        case .storage: "house"
        case .loan, .lease: "banknote"
        case .fines: "exclamationmark.triangle"
        case .accessories: "bag"
        case .other: "creditcard"
        }
    }
}

enum DocumentType: String, CaseIterable, Codable, Identifiable {
    case insurance, registration, warranty, inspection, title, receipt, manual, other
    var id: String { rawValue }
    /// Papers added from the Docs tab's Documents section (insurance cards have their own form).
    static let paperTypes: [DocumentType] = [.registration, .title, .inspection, .warranty, .receipt, .manual, .other]
    var label: String {
        switch self {
        case .insurance: "Insurance Card"
        case .registration: "Registration"
        case .warranty: "Warranty"
        case .inspection: "Inspection"
        case .title: "Title"
        case .receipt: "Receipt"
        case .manual: "Manual"
        case .other: "Other"
        }
    }
    var symbol: String {
        switch self {
        case .insurance: "shield"
        case .registration: "doc.text"
        case .warranty: "checkmark.shield"
        case .inspection: "checkmark.seal"
        case .title: "doc.richtext"
        case .receipt: "receipt"
        case .manual: "book"
        case .other: "doc"
        }
    }
}

enum EntryKind: String, CaseIterable, Codable, Identifiable {
    case service, fuel, expense
    var id: String { rawValue }
    var label: String {
        switch self {
        case .service: "Service"
        case .fuel: "Fuel"
        case .expense: "Expense"
        }
    }
    var symbol: String {
        switch self {
        case .service: "wrench.and.screwdriver.fill"
        case .fuel: "fuelpump.fill"
        case .expense: "creditcard.fill"
        }
    }
}
