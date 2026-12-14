import SwiftUI
import SwiftData
import PhotosUI

struct GarageView: View {
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @State private var showAdd = false
    @State private var showParts = false

    var body: some View {
        NavigationStack {
            List {
                let active = vehicles.filter { !$0.isRetired }
                let retired = vehicles.filter(\.isRetired)
                Section {
                    ForEach(active) { v in
                        NavigationLink(value: v) { VehicleRow(vehicle: v) }
                    }
                    if !vehicles.isEmpty {
                        Button { showAdd = true } label: { Label("Add Vehicle", systemImage: "plus") }
                    }
                }
                if !retired.isEmpty {
                    Section("Retired") {
                        ForEach(retired) { v in
                            NavigationLink(value: v) { VehicleRow(vehicle: v).opacity(0.6) }
                        }
                    }
                }
            }
            .overlay {
                if vehicles.isEmpty {
                    EmptyStateView(title: "No Vehicles Yet", message: "Tap + to add a car, motorcycle, boat or anything with an engine.", symbol: "car.2")
                }
            }
            .navigationTitle("Garage")
            .navigationDestination(for: Vehicle.self) { VehicleDetailView(vehicle: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showParts = true } label: { Label("Parts", systemImage: "shippingbox") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                        .accessibilityLabel("Add vehicle")
                }
            }
            .sheet(isPresented: $showAdd) { VehicleEditView(vehicle: nil) }
            .sheet(isPresented: $showParts) { NavigationStack { PartsInventoryView() } }
        }
    }
}

struct VehicleRow: View {
    let vehicle: Vehicle
    var body: some View {
        HStack(spacing: 12) {
            VehiclePhoto(vehicle: vehicle, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(vehicle.displayName).font(.headline)
                if !vehicle.subtitle.isEmpty, vehicle.subtitle != vehicle.displayName {
                    Text(vehicle.subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(Fmt.distance(vehicle.odometer, vehicle.distanceUnit)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            let due = vehicle.allSchedules.filter { $0.status == .overdue }.count
            if due > 0 {
                Label("\(due)", systemImage: "exclamationmark.circle.fill").foregroundStyle(.red).font(.caption.bold())
            }
        }
        .padding(.vertical, 4)
    }
}

struct VehicleEditView: View {
    let vehicle: Vehicle?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var kind: VehicleKind = .car
    @State private var make = ""
    @State private var model = ""
    @State private var year = Calendar.current.component(.year, from: .now)
    @State private var vin = ""
    @State private var plate = ""
    @State private var hasRegistration = false
    @State private var registration = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var color = ""
    @State private var odometer: Double?
    @State private var unit: DistanceUnit = Locale.current.measurementSystem == .us ? .miles : .kilometers
    @State private var currency = Locale.current.currency?.identifier ?? "USD"
    @State private var photoData: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var hasPurchase = false
    @State private var purchaseDate = Date.now
    @State private var purchasePrice: Double?
    @State private var purchaseOdometer: Double?
    @State private var engine = ""
    @State private var tireSize = ""
    @State private var tirePressure = ""
    @State private var oilType = ""
    @State private var specNotes = ""
    @State private var trim = ""
    @State private var hasInService = false
    @State private var inService = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        VStack(spacing: 10) {
                            Group {
                                if let d = photoData, let img = UIImage(data: d) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                } else {
                                    Image(systemName: kind.symbol).font(.system(size: 40)).foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 120, height: 90)
                            .background(Color.secondary.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            HStack {
                                PhotosPicker(selection: $photoItem, matching: .images) { Label("Library", systemImage: "photo") }
                                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                    Button { showCamera = true } label: { Label("Camera", systemImage: "camera") }
                                }
                                if photoData != nil {
                                    Button(role: .destructive) { photoData = nil } label: { Image(systemName: "trash") }
                                }
                            }
                            .buttonStyle(.bordered).controlSize(.small)
                        }
                        Spacer()
                    }
                }
                Section("Vehicle") {
                    TextField("Nickname (optional)", text: $name)
                    Picker("Type", selection: $kind) {
                        ForEach(VehicleKind.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    TextField("Make", text: $make)
                    TextField("Model", text: $model)
                    TextField("Trim (e.g. Rubicon 4xe, SE)", text: $trim)
                    Stepper("Year: \(String(year))", value: $year, in: 1900...2100)
                    TextField("Color", text: $color)
                }
                if let p = FactoryCatalog.match(make: make, model: model, trim: trim, name: name, year: year) {
                    Section {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Factory plan found: \(p.name)").font(.subheadline.weight(.semibold))
                                Text("Owner's manual, maintenance schedule and warranty tracking will be set up.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.ok) }
                        Toggle("Track Warranty From In-Service Date", isOn: $hasInService)
                        if hasInService {
                            DatePicker("In-service date", selection: $inService, displayedComponents: .date)
                        }
                    } footer: {
                        Text("The in-service date is the day the vehicle was first sold new. It's on your bill of sale or warranty booklet.")
                    }
                }
                Section {
                    TextField("VIN", text: $vin).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    TextField("License plate", text: $plate).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    Toggle("Registration Expiry", isOn: $hasRegistration)
                    if hasRegistration {
                        DatePicker("Expires", selection: $registration, displayedComponents: .date)
                    }
                } header: { Text("Identification") } footer: {
                    Text("Plate, VIN and registration show on the dashboard. You'll get a reminder a month before the registration runs out.")
                }
                Section("Odometer & Units") {
                    TextField("Current odometer", value: $odometer, format: .number).keyboardType(.numberPad)
                    Picker("Distance", selection: $unit) {
                        ForEach(DistanceUnit.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Currency", selection: $currency) {
                        ForEach(Self.currencies, id: \.self) { Text($0).tag($0) }
                    }
                }
                Section("Purchase") {
                    Toggle("Track Purchase", isOn: $hasPurchase)
                    if hasPurchase {
                        DatePicker("Date", selection: $purchaseDate, displayedComponents: .date)
                        LabeledContent("Price") {
                            TextField("0", value: $purchasePrice, format: .currency(code: currency).precision(.fractionLength(0...2)))
                                .decimalField().multilineTextAlignment(.trailing)
                        }
                        LabeledContent("Mileage at Purchase") {
                            TextField("0", value: $purchaseOdometer, format: .number)
                                .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        }
                    }
                }
                if let vehicle {
                    Section("Extended Warranty") { ExtendedWarrantyButton(vehicle: vehicle) }
                }
                Section("Specs") {
                    TextField("Engine", text: $engine)
                    TextField("Tire size", text: $tireSize)
                    TextField("Tire pressure", text: $tirePressure)
                    TextField("Oil type", text: $oilType)
                    TextField("Notes", text: $specNotes, axis: .vertical)
                }
            }
            .navigationTitle(vehicle == nil ? "New Vehicle" : "Edit Vehicle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commitEditing(then: save) }.disabled(make.isEmpty && model.isEmpty && name.isEmpty)
                }
            }
            .onChange(of: photoItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        photoData = img.jpegForStorage(maxDimension: 1200)
                    }
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraPicker { photoData = $0.jpegForStorage(maxDimension: 1200) }.ignoresSafeArea()
            }
            .onAppear(perform: load)
        }
    }

    static let currencies: [String] = {
        let common = ["USD", "CAD", "EUR", "GBP", "AUD", "NZD", "MXN", "JPY", "CHF", "SEK", "NOK", "DKK", "INR", "ZAR", "BRL"]
        let local = Locale.current.currency?.identifier
        return local.map { common.contains($0) ? common : [$0] + common } ?? common
    }()

    private func load() {
        guard let v = vehicle else { return }
        name = v.name; kind = v.kind; make = v.make; model = v.model; year = v.year
        vin = v.vin; plate = v.plate
        hasRegistration = v.registrationExpires != nil; registration = v.registrationExpires ?? (Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now); color = v.color; odometer = v.odometer
        unit = v.distanceUnit; currency = v.currencyCode; photoData = v.photoData
        hasPurchase = v.purchaseDate != nil; purchaseDate = v.purchaseDate ?? .now
        purchasePrice = v.purchasePrice > 0 ? v.purchasePrice : nil
        purchaseOdometer = v.purchaseOdometer > 0 ? v.purchaseOdometer : nil
        engine = v.engine; tireSize = v.tireSize; tirePressure = v.tirePressure; oilType = v.oilType; specNotes = v.specNotes
        trim = v.trim; hasInService = v.inServiceDate != nil; inService = v.inServiceDate ?? v.purchaseDate ?? .now
    }

    private func save() {
        let v = vehicle ?? Vehicle()
        if vehicle == nil { context.insert(v) }
        v.name = name; v.kind = kind; v.make = make; v.model = model; v.year = year
        v.registrationExpires = hasRegistration ? registration : nil
        v.vin = vin; v.plate = plate; v.color = color
        v.distanceUnit = unit; v.currencyCode = currency; v.photoData = photoData
        v.purchaseDate = hasPurchase ? purchaseDate : nil
        v.purchasePrice = hasPurchase ? (purchasePrice ?? 0) : 0
        let newPurchaseOdo = hasPurchase ? (purchaseOdometer ?? 0) : 0
        if newPurchaseOdo != v.purchaseOdometer {
            v.purchaseOdometer = newPurchaseOdo
            // Keep it in the odometer history (without changing today's reading).
            if newPurchaseOdo > 0 { v.addHistoricReading(newPurchaseOdo, date: purchaseDate, in: context) }
        }
        v.engine = engine; v.tireSize = tireSize; v.tirePressure = tirePressure; v.oilType = oilType; v.specNotes = specNotes
        v.trim = trim
        let newInService: Date? = hasInService ? inService : nil
        let inServiceChanged = v.inServiceDate != newInService
        v.inServiceDate = newInService
        let profile = FactoryCatalog.match(make: make, model: model, trim: trim, name: name, year: year)
        let isNewMatch = profile != nil && v.factoryProfileID != profile?.id
        v.factoryProfileID = profile?.id ?? ""
        if let o = odometer, o != v.odometer {
            if o > v.odometer { v.recordOdometer(o, source: "Vehicle", in: context) } else { v.odometer = o }
            NotificationManager.shared.checkMileage(for: v)
        }
        // A newly matched factory plan becomes reminders right away.
        if isNewMatch, let profile, v.allSchedules.isEmpty {
            FactoryPlanner.apply(profile, to: v, context: context)
            Task {
                _ = await NotificationManager.shared.requestAuthorization()
                NotificationManager.shared.rescheduleAll(context)
            }
        } else if inServiceChanged, let profile {
            FactoryPlanner.realignDates(profile, for: v)
            NotificationManager.shared.rescheduleAll(context)
        }
        dismiss()
    }
}
