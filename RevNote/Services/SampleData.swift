import UIKit
import SwiftData

/// Demo data for trying the app and for simulator testing (`-seedSampleData` launch argument).
enum SampleData {
    static func deleteAll(_ context: ModelContext) {
        for type in AppSchema.models {
            try? context.delete(model: type)
        }
        try? context.save()
        // Start fresh: default presets come back on next launch, and old reminder bookkeeping is cleared.
        UserDefaults.standard.removeObject(forKey: "defaultPresetsInstalled.v2")
        UserDefaults.standard.removeObject(forKey: "sentReminderKeys")
    }

    /// The owner's own vehicles, for simulator testing (`-seedMyVehicles`). Odometer readings are placeholders.
    static func addOwnerVehicles(into context: ModelContext) {
        let jeep = Vehicle(name: "Rubicon", kind: .suv)
        jeep.make = "Jeep"; jeep.model = "Wrangler"; jeep.trim = "Rubicon 4xe"; jeep.year = 2025
        jeep.engine = "2.0L turbo plug-in hybrid"; jeep.distanceUnit = .miles; jeep.currencyCode = "USD"
        jeep.photoData = carImage(color: UIColor(red: 0.85, green: 0.55, blue: 0.10, alpha: 1)).jpegData(compressionQuality: 0.8)
        context.insert(jeep)
        jeep.recordOdometer(8_400, source: "Vehicle", in: context)
        let rav = Vehicle(name: "RAV4", kind: .suv)
        rav.make = "Toyota"; rav.model = "RAV4 Hybrid"; rav.trim = "SE"; rav.year = 2024
        rav.engine = "2.5L hybrid AWD"; rav.oilType = "0W-16 synthetic"; rav.distanceUnit = .miles; rav.currencyCode = "USD"
        rav.photoData = carImage(color: UIColor(red: 0.55, green: 0.60, blue: 0.66, alpha: 1)).jpegData(compressionQuality: 0.8)
        context.insert(rav)
        rav.recordOdometer(18_900, source: "Vehicle", in: context)
        for v in [jeep, rav] {
            if let p = FactoryCatalog.profile(for: v) { FactoryPlanner.apply(p, to: v, context: context) }
        }
        try? context.save()
    }

    static func load(into context: ModelContext) {
        let cal = Calendar.current
        func ago(_ days: Int) -> Date { cal.date(byAdding: .day, value: -days, to: .now)! }

        // Vehicle 1: daily driver
        let car = Vehicle(name: "Blue Commuter", kind: .car)
        car.make = "Honda"; car.model = "Civic"; car.year = 2019; car.color = "Aegean Blue"
        car.vin = "2HGFC2F69KH512345"; car.plate = "MLW 2019"
        car.distanceUnit = .miles; car.currencyCode = "USD"
        car.engine = "2.0L inline-4"; car.tireSize = "215/55R16"; car.tirePressure = "32 psi"; car.oilType = "0W-20 synthetic, 4.4 qt"
        car.photoData = carImage(color: UIColor(red: 0.18, green: 0.38, blue: 0.75, alpha: 1)).jpegData(compressionQuality: 0.8)
        car.purchaseDate = ago(900); car.purchasePrice = 18500
        context.insert(car)

        // Vehicle 2: truck
        let truck = Vehicle(name: "Work Truck", kind: .truck)
        truck.make = "Ford"; truck.model = "F-150"; truck.year = 2016; truck.color = "Oxford White"
        truck.vin = "1FTEW1EF4GFA67890"; truck.plate = "TRK 816"
        truck.distanceUnit = .miles; truck.currencyCode = "USD"
        truck.photoData = carImage(color: UIColor(white: 0.85, alpha: 1)).jpegData(compressionQuality: 0.8)
        context.insert(truck)

        // Fuel logs, one every ~10 days for a year
        var odo = 41_000.0
        var truckOdo = 88_000.0
        for i in stride(from: 360, through: 3, by: -10) {
            let miles = Double.random(in: 280...340)
            odo += miles
            let gal = (miles / Double.random(in: 31...36) * 100).rounded() / 100
            let price = (Double.random(in: 3.15...3.85) * 1000).rounded() / 1000
            let f = FuelLog(date: ago(i))
            f.odometer = odo.rounded(); f.volume = gal; f.pricePerUnit = price; f.totalCost = (gal * price * 100).rounded() / 100
            f.station = ["Shell", "Costco", "Speedway", "Meijer"].randomElement()!
            context.insert(f); f.vehicle = car
            car.recordOdometer(f.odometer, date: f.date, source: "Fuel", in: context)

            if i % 20 == 0 {
                let tm = Double.random(in: 320...420)
                truckOdo += tm
                let tg = (tm / Double.random(in: 16...19) * 100).rounded() / 100
                let t = FuelLog(date: ago(i))
                t.odometer = truckOdo.rounded(); t.volume = tg; t.pricePerUnit = price; t.totalCost = (tg * price * 100).rounded() / 100
                t.station = "Speedway"
                context.insert(t); t.vehicle = truck
                truck.recordOdometer(t.odometer, date: t.date, source: "Fuel", in: context)
            }
        }

        // Parts inventory
        let filter = Part(name: "Oil filter"); filter.brand = "Fram"; filter.partNumber = "XG7317"; filter.quantity = 3; filter.unitCost = 9.49
        let oil = Part(name: "0W-20 synthetic oil (qt)"); oil.brand = "Mobil 1"; oil.quantity = 10; oil.unitCost = 7.25
        let wipers = Part(name: "Wiper blade 26\""); wipers.brand = "Bosch"; wipers.quantity = 2; wipers.unitCost = 21.99
        [filter, oil, wipers].forEach { context.insert($0) }

        // Services
        func service(_ v: Vehicle, _ days: Int, _ cat: ServiceCategory, _ title: String, _ odo: Double, _ cost: Double,
                     vendor: String = "", diy: Bool = false, notes: String = "") -> ServiceRecord {
            let s = ServiceRecord(date: ago(days), category: cat)
            s.title = title; s.odometer = odo; s.cost = cost; s.vendor = vendor; s.isDIY = diy; s.notes = notes
            context.insert(s); s.vehicle = v
            return s
        }
        _ = service(car, 330, .oilChange, "Synthetic oil + filter", 42_100, 69.99, vendor: "Quick Lube Plus")
        _ = service(car, 280, .tires, "Rotate and balance", 43_600, 39.95, vendor: "Discount Tire")
        let brakes = service(car, 200, .brakes, "Front pads and rotors", 46_200, 412.80, vendor: "Main Street Auto",
                             notes: "Rear pads at 6 mm, recheck in 12 months")
        brakes.attachments = [Attachment(filename: "Receipt-brakes.jpg", contentType: "image/jpeg",
                                         data: receiptImage(vendor: "MAIN STREET AUTO", total: 412.80, date: ago(200)).jpegData(compressionQuality: 0.85)!)]
        let diyOil = service(car, 150, .oilChange, "DIY oil change", 47_900, 0, diy: true)
        let u1 = PartUsage(part: filter, quantity: 1); context.insert(u1); u1.service = diyOil
        let u2 = PartUsage(part: oil, quantity: 4.5); context.insert(u2); u2.service = diyOil
        _ = service(car, 95, .inspection, "State safety inspection", 49_800, 35, vendor: "Main Street Auto")
        _ = service(car, 40, .filters, "Engine + cabin air filters", 51_100, 54.20, vendor: "Main Street Auto")
        _ = service(truck, 300, .battery, "New battery (Group 65)", 89_200, 219.99, vendor: "AutoZone")
        _ = service(truck, 120, .repair, "Replace serpentine belt", 92_300, 186.40, vendor: "Main Street Auto")
        _ = service(truck, 60, .oilChange, "Oil change 5W-20", 93_100, 89.95, vendor: "Quick Lube Plus")

        // Expenses
        func expense(_ v: Vehicle, _ days: Int, _ cat: ExpenseCategory, _ title: String, _ amt: Double, _ vendor: String) {
            let e = Expense(date: ago(days), category: cat)
            e.title = title; e.amount = amt; e.vendor = vendor
            context.insert(e); e.vehicle = v
        }
        for m in stride(from: 330, through: 0, by: -30) {
            expense(car, m, .insurance, "Monthly premium", 112.40, "State Farm")
        }
        expense(car, 250, .registration, "Plate renewal", 128.00, "Secretary of State")
        expense(car, 180, .detailing, "Full detail", 149.00, "Shine Shop")
        expense(car, 70, .parking, "Airport parking (4 days)", 72.00, "DTW Parking")
        expense(car, 20, .tolls, "Toll road", 8.75, "Turnpike")
        expense(truck, 210, .registration, "Plate renewal", 165.00, "Secretary of State")
        expense(truck, 90, .accessories, "Bed liner", 289.00, "Truck Outfitters")

        // Schedules
        func schedule(_ v: Vehicle, _ title: String, _ cat: ServiceCategory, months: Int, dist: Double, lastDays: Int, lastOdo: Double) {
            let s = MaintenanceSchedule(title: title, category: cat)
            s.intervalMonths = months; s.intervalDistance = dist
            s.lastDoneDate = ago(lastDays); s.lastDoneOdometer = lastOdo
            context.insert(s); s.vehicle = v
        }
        schedule(car, "Oil Change", .oilChange, months: 6, dist: 5000, lastDays: 150, lastOdo: 47_900)
        schedule(car, "Tire Rotation", .tires, months: 6, dist: 6000, lastDays: 280, lastOdo: 43_600)
        schedule(car, "State Inspection", .inspection, months: 12, dist: 0, lastDays: 95, lastOdo: 49_800)
        schedule(truck, "Oil Change", .oilChange, months: 6, dist: 5000, lastDays: 60, lastOdo: 93_100)
        schedule(truck, "Transmission Fluid", .fluids, months: 48, dist: 50_000, lastDays: 1200, lastOdo: 52_000)

        // Documents
        let ins = VehicleDocument(title: "Insurance card", type: .insurance)
        ins.expiryDate = cal.date(byAdding: .day, value: 24, to: .now)
        ins.notes = "Policy #SF-0000000"
        context.insert(ins); ins.vehicle = car
        let reg = VehicleDocument(title: "Registration", type: .registration)
        reg.expiryDate = cal.date(byAdding: .month, value: 4, to: .now)
        context.insert(reg); reg.vehicle = truck

        // Presets
        context.insert(ExpensePreset(name: "Insurance", category: .insurance, amount: 112.40))
        context.insert(ExpensePreset(name: "Car Wash", category: .wash, amount: 12))

        try? context.save()
    }

    /// Simple illustrated vehicle silhouette for demo photos.
    static func carImage(color: UIColor) -> UIImage {
        let size = CGSize(width: 800, height: 500)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [UIColor(red: 0.55, green: 0.78, blue: 0.95, alpha: 1).cgColor,
                                        UIColor(red: 0.92, green: 0.96, blue: 1, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 360), options: [])
            UIColor(white: 0.35, alpha: 1).setFill()
            UIRectFill(CGRect(x: 0, y: 360, width: 800, height: 140))
            color.setFill()
            UIBezierPath(roundedRect: CGRect(x: 110, y: 230, width: 580, height: 110), cornerRadius: 40).fill()
            UIBezierPath(roundedRect: CGRect(x: 230, y: 160, width: 320, height: 110), cornerRadius: 50).fill()
            UIColor(white: 0.9, alpha: 0.9).setFill()
            UIBezierPath(roundedRect: CGRect(x: 260, y: 180, width: 125, height: 65), cornerRadius: 18).fill()
            UIBezierPath(roundedRect: CGRect(x: 400, y: 180, width: 125, height: 65), cornerRadius: 18).fill()
            UIColor.black.setFill()
            UIBezierPath(ovalIn: CGRect(x: 180, y: 290, width: 110, height: 110)).fill()
            UIBezierPath(ovalIn: CGRect(x: 510, y: 290, width: 110, height: 110)).fill()
            UIColor.lightGray.setFill()
            UIBezierPath(ovalIn: CGRect(x: 210, y: 320, width: 50, height: 50)).fill()
            UIBezierPath(ovalIn: CGRect(x: 540, y: 320, width: 50, height: 50)).fill()
        }
    }

    /// A rendered receipt, also handy for testing OCR in the simulator.
    static func receiptImage(vendor: String, total: Double, date: Date) -> UIImage {
        let size = CGSize(width: 600, height: 900)
        return UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            var y: CGFloat = 50
            func line(_ s: String, _ font: UIFont, center: Bool = false) {
                let style = NSMutableParagraphStyle()
                style.alignment = center ? .center : .left
                (s as NSString).draw(in: CGRect(x: 50, y: y, width: 500, height: 40),
                                     withAttributes: [.font: font, .foregroundColor: UIColor.black, .paragraphStyle: style])
                y += font.lineHeight + 14
            }
            let mono = UIFont.monospacedSystemFont(ofSize: 24, weight: .regular)
            line(vendor, .boldSystemFont(ofSize: 34), center: true)
            line("1200 Main St", mono, center: true)
            line("Date: \(date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year()))", mono)
            y += 20
            let sub = (total / 1.06 * 100).rounded() / 100
            line("Brake pads      \(String(format: "%8.2f", sub * 0.45))", mono)
            line("Rotors (2)      \(String(format: "%8.2f", sub * 0.30))", mono)
            line("Labor           \(String(format: "%8.2f", sub * 0.25))", mono)
            y += 20
            line("Subtotal        \(String(format: "%8.2f", sub))", mono)
            line("Tax             \(String(format: "%8.2f", total - sub))", mono)
            line("TOTAL           \(String(format: "%8.2f", total))", UIFont.monospacedSystemFont(ofSize: 26, weight: .bold))
            y += 30
            line("Thank you!", mono, center: true)
        }
    }
}
