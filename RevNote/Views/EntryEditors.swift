import SwiftUI
import SwiftData

// MARK: - Service

struct ServiceEditView: View {
    var record: ServiceRecord?
    var preselected: Vehicle?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Part.name) private var parts: [Part]

    @State private var vehicle: Vehicle?
    @State private var category: ServiceCategory = .oilChange
    @State private var title = ""
    @State private var date = Date.now
    @State private var odometer: Double?
    @State private var cost: Double?
    @State private var vendor = ""
    @State private var shopName = ""
    @State private var shopAddress = ""
    @State private var latitude = 0.0
    @State private var longitude = 0.0
    @State private var pickingShop = false
    @State private var isDIY = false
    @State private var notes = ""
    @State private var drafts: [DraftAttachment] = []
    @State private var picker = AttachmentPicker()
    @State private var usages: [(part: Part, qty: Double, existing: PartUsage?)] = []
    @State private var markScheduleDone = true
    @State private var ocr: ReceiptOCR.Result?
    @State private var scanning = false
    @State private var showDelete = false

    var initialCategory: ServiceCategory?

    var autoCapture = false
    @State private var didAutoCapture = false
    /// Pre-fill from a finished appointment.
    var initialTitle = ""
    var initialVendor = ""
    var initialAddress = ""
    var initialDate: Date?

    init(record: ServiceRecord? = nil, preselected: Vehicle? = nil, initialCategory: ServiceCategory? = nil, autoCapture: Bool = false,
         initialTitle: String = "", initialVendor: String = "", initialAddress: String = "", initialDate: Date? = nil) {
        self.record = record
        self.preselected = preselected
        self.initialCategory = initialCategory
        self.autoCapture = autoCapture
        self.initialTitle = initialTitle
        self.initialVendor = initialVendor
        self.initialAddress = initialAddress
        self.initialDate = initialDate
    }

    private var matchingSchedules: [MaintenanceSchedule] {
        vehicle?.allSchedules.filter { $0.category == category } ?? []
    }
    private var partsTotal: Double { usages.reduce(0) { $0 + $1.qty * ($1.existing?.unitCost ?? $1.part.unitCost) } }
    private var currency: String { vehicle?.currencyCode ?? "USD" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VehiclePicker(selection: $vehicle)
                    Picker("Category", selection: $category) {
                        ForEach(ServiceCategory.choices(including: category)) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    TextField("Description (e.g. Synthetic oil + filter)", text: $title)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Odometer (\(vehicle?.distanceUnit.abbr ?? "mi"))", value: $odometer, format: .number).keyboardType(.numberPad)
                }
                Section("Cost") {
                    TextField(partsTotal > 0 ? "Labor / other cost" : "Cost", value: $cost, format: .number).decimalField()
                    Toggle("Did It Myself (DIY)", isOn: $isDIY)
                }
                Section {
                    Button { pickingShop = true } label: {
                        Label(vendor.isEmpty && shopName.isEmpty
                                ? (isDIY ? "Find Parts Store" : "Find Shop or Service Center")
                                : (isDIY ? "Choose a Different Store" : "Choose a Different Shop"),
                              systemImage: "mappin.and.ellipse")
                    }
                    .sheet(isPresented: $pickingShop) {
                        PlacePickerView(kind: isDIY ? .parts : .service, initialQuery: vendor) { p in
                            vendor = p.name; shopAddress = p.address; latitude = p.latitude; longitude = p.longitude
                        }
                    }
                    TextField(isDIY ? "Store (e.g. AutoZone)" : "Company (e.g. dealer or chain)", text: $vendor)
                    TextField(isDIY ? "Store location name" : "Shop or location name", text: $shopName)
                    TextField("Address", text: $shopAddress, axis: .vertical)
                        .textContentType(.fullStreetAddress)
                } header: {
                    Text(isDIY ? "Where Parts Were Bought" : "Where It Was Done")
                } footer: {
                    if isDIY { Text("You did the work. Add the store where you bought the parts or supplies, if you like.") }
                }
                Section {
                    ForEach(usages.indices, id: \.self) { i in
                        HStack {
                            Text(usages[i].part.name)
                            Spacer()
                            Stepper("× \(Fmt.number(usages[i].qty))", value: $usages[i].qty, in: 0...999)
                                .fixedSize()
                        }
                    }
                    .onDelete { usages.remove(atOffsets: $0) }
                    if !parts.isEmpty {
                        Menu {
                            ForEach(parts.filter { p in !usages.contains { $0.part == p } }) { p in
                                Button("\(p.name) (\(Fmt.number(p.quantity)) on hand)") { usages.append((p, 1, nil)) }
                            }
                        } label: { Label("Use Part from Inventory", systemImage: "shippingbox") }
                    } else {
                        Text("Add parts in Garage › Parts to pull them into services.").font(.footnote).foregroundStyle(.secondary)
                    }
                    if partsTotal > 0 {
                        LabeledContent("Parts", value: Fmt.money(partsTotal, currency))
                        LabeledContent("Total", value: Fmt.money(partsTotal + (cost ?? 0), currency)).bold()
                    }
                } header: { Text("Parts Used") }

                if let r = ocr {
                    Section { OCRSuggestion(result: r, currency: currency, apply: { applyOCR(r) }, dismiss: { ocr = nil }) }
                } else if scanning {
                    Section { HStack { ProgressView(); Text("Reading receipt…") } }
                }
                AttachmentsSection(drafts: $drafts, picker: picker)
                Section("Notes") { TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...8) }
                if !matchingSchedules.isEmpty {
                    Section {
                        Toggle("Reset \"\(matchingSchedules.map(\.title).joined(separator: ", "))\" schedule", isOn: $markScheduleDone)
                    } footer: { Text("Marks the matching maintenance schedule as done at this date and odometer.") }
                }
                if record != nil {
                    Section { Button("Delete Service", role: .destructive) { showDelete = true } }
                }
            }
            .attachmentPickers(picker, drafts: $drafts) { img in runOCR(img) }
            .navigationTitle(record == nil ? "Log Service" : "Edit Service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { commitEditing(then: save) }.disabled(vehicle == nil) }
            }
            .confirmationDialog("Delete this service?", isPresented: $showDelete) {
                Button("Delete", role: .destructive) {
                    if let r = record { restoreParts(r); context.delete(r) }
                    dismiss()
                }
            }
            .onAppear(perform: load)
            .task {
                guard autoCapture, !didAutoCapture else { return }
                didAutoCapture = true
                try? await Task.sleep(for: .milliseconds(450))
                picker.startCapture()
            }
        }
    }

    private func load() {
        guard vehicle == nil else { return }
        if let r = record {
            vehicle = r.vehicle; category = r.category; title = r.title; date = r.date
            odometer = r.odometer > 0 ? r.odometer : nil; cost = r.cost; vendor = r.vendor
            shopName = r.shopName; shopAddress = r.shopAddress; latitude = r.latitude; longitude = r.longitude
            isDIY = r.isDIY; notes = r.notes
            drafts = (r.attachments ?? []).map(DraftAttachment.init(existing:))
            usages = (r.partUsages ?? []).compactMap { u in u.part.map { ($0, u.quantity, u) } }
            markScheduleDone = false
        } else {
            vehicle = preselected
            if let initialCategory { category = initialCategory }
            odometer = preselected.map(\.odometer).flatMap { $0 > 0 ? $0 : nil }
            if !initialTitle.isEmpty { title = initialTitle }
            if !initialVendor.isEmpty { vendor = initialVendor; isDIY = false }
            if !initialAddress.isEmpty { shopAddress = initialAddress }
            if let initialDate { date = min(initialDate, .now) }
        }
    }

    private func runOCR(_ img: UIImage) {
        scanning = true
        Task {
            let r = await ReceiptOCR.scan(img)
            scanning = false
            if r.total != nil || r.date != nil { ocr = r }
        }
    }

    private func applyOCR(_ r: ReceiptOCR.Result) {
        if let t = r.total { cost = max(0, t - partsTotal) }
        if let d = r.date { date = d }
        if let v = r.vendor, vendor.isEmpty { vendor = v; isDIY = false }
        ocr = nil
    }

    private func restoreParts(_ r: ServiceRecord) {
        for u in r.partUsages ?? [] { u.part?.quantity += u.quantity }
    }

    private func save() {
        guard let vehicle else { return }
        let r = record ?? ServiceRecord()
        let previousOdometer = record?.odometer
        if record == nil { context.insert(r) }
        r.vehicle = vehicle
        r.category = category; r.title = title; r.date = date
        r.odometer = odometer ?? 0; r.cost = cost ?? 0
        r.isDIY = isDIY; r.vendor = vendor; r.notes = notes
        r.shopName = shopName; r.shopAddress = shopAddress
        r.latitude = latitude; r.longitude = longitude
        DraftAttachment.sync(drafts, current: r.attachments ?? [], context: context) { $0.service = r }

        // Parts: give back old quantities, then take the new ones.
        restoreParts(r)
        for u in r.partUsages ?? [] where !usages.contains(where: { $0.existing == u && $0.qty > 0 }) { context.delete(u) }
        for item in usages where item.qty > 0 {
            let u = item.existing ?? PartUsage(part: item.part, quantity: item.qty)
            if item.existing == nil { context.insert(u); u.service = r }
            u.quantity = item.qty
            item.part.quantity = max(0, item.part.quantity - item.qty)
        }

        // Only a new or changed reading goes into the odometer history (re-saving doesn't duplicate it).
        if let o = odometer, o > 0, o != previousOdometer {
            vehicle.recordOdometer(o, date: date, source: "Service", in: context)
        }
        if markScheduleDone {
            // Logging an older service from your records doesn't move a reminder backward.
            for s in matchingSchedules where date >= s.lastDoneDate.addingTimeInterval(-86_400) {
                s.markDone(date: date, odometer: odometer ?? vehicle.odometer)
            }
        }
        NotificationManager.shared.checkMileage(for: vehicle)
        NotificationManager.shared.rescheduleAll(context)
        dismiss()
    }
}

// MARK: - Fuel

struct FuelEditView: View {
    var log: FuelLog?
    var preselected: Vehicle?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var vehicle: Vehicle?
    @State private var date = Date.now
    @State private var odometer: Double?
    @State private var volume: Double?
    @State private var price: Double?
    @State private var total: Double?
    /// The fields the user typed in, and the one RevNote fills in from the other two.
    @State private var edited: Set<Field> = []
    @State private var target: Field?
    @State private var lastPrice: Double?
    @State private var fuelType: FuelType = .gasoline
    @State private var grade: FuelGrade = .none
    @State private var isFull = true
    @State private var missed = false
    @State private var station = ""
    @State private var stationAddress = ""
    @State private var latitude = 0.0
    @State private var longitude = 0.0
    @State private var notes = ""
    @State private var drafts: [DraftAttachment] = []
    @State private var picker = AttachmentPicker()
    @State private var ocr: ReceiptOCR.Result?
    @State private var showDelete = false

    var autoCapture = false
    @State private var didAutoCapture = false

    init(log: FuelLog? = nil, preselected: Vehicle? = nil, autoCapture: Bool = false) {
        self.log = log
        self.preselected = preselected
        self.autoCapture = autoCapture
    }

    private var unit: String { fuelType.volumeUnit(for: vehicle?.distanceUnit ?? .miles) }
    private var currency: String { vehicle?.currencyCode ?? "USD" }
    private var unitName: String { unit == "gal" ? "Gallons" : unit == "L" ? "Liters" : "kWh" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VehiclePicker(selection: $vehicle)
                    DatePicker("Date", selection: $date)
                    TextField("Odometer (\(vehicle?.distanceUnit.abbr ?? "mi"))", value: $odometer, format: .number).keyboardType(.numberPad)
                    Picker("Fuel", selection: $fuelType) { ForEach(FuelType.allCases) { Text($0.label).tag($0) } }
                    if FuelGrade.choices(for: fuelType).count > 1 {
                        Picker(fuelType == .diesel ? "Grade" : "Octane", selection: $grade) {
                            ForEach(FuelGrade.choices(for: fuelType)) { Text($0.label).tag($0) }
                        }
                    }
                }
                Section {
                    amountRow(unitName, field: .volume, value: binding(.volume), format: .number.precision(.fractionLength(0...3)))
                    amountRow("Price per \(unit)", field: .price, value: binding(.price),
                              format: .currency(code: currency).precision(.fractionLength(2...3)))
                    amountRow("Total Cost", field: .total, value: binding(.total),
                              format: .currency(code: currency).precision(.fractionLength(2)))
                } header: { Text("Fill-Up") } footer: {
                    if let lastPrice, price == nil {
                        Text("Enter any two; the third is calculated. Last time you paid \(Fmt.money(lastPrice, currency)) per \(unit).")
                    } else {
                        Text("Enter any two; the third is calculated.")
                    }
                }
                Section {
                    Toggle(fuelType == .electric ? "Charged to Full" : "Filled the Tank", isOn: $isFull)
                    Toggle("Missed Logging the Previous Fill-Up", isOn: $missed)
                } footer: { Text("Economy is measured between full fill-ups that have an odometer reading. Partial fills roll into the next full one.") }
                Section(fuelType == .electric ? "Charging Station" : "Gas Station") {
                    PlaceFields(kind: fuelType == .electric ? .charging : .fuel,
                                namePrompt: fuelType == .electric ? "Charger / location" : "Station",
                                name: $station, address: $stationAddress, latitude: $latitude, longitude: $longitude)
                }
                if let r = ocr {
                    Section { OCRSuggestion(result: r, currency: currency, apply: {
                        if let t = r.total { binding(.total).wrappedValue = t }
                        if let d = r.date { date = d }
                        if let v = r.vendor, station.isEmpty { station = v }
                        ocr = nil
                    }, dismiss: { ocr = nil }) }
                }
                AttachmentsSection(drafts: $drafts, picker: picker, title: "Receipt")
                Section("Notes") { TextField("Notes", text: $notes, axis: .vertical) }
                if log != nil {
                    Section { Button("Delete Fill-Up", role: .destructive) { showDelete = true } }
                }
            }
            .onChange(of: vehicle) {
                guard log == nil, let last = vehicle?.allFuel.max(by: { $0.date < $1.date }) else { lastPrice = nil; return }
                fuelType = last.fuelType
                grade = last.grade
                lastPrice = last.pricePerUnit > 0 ? last.pricePerUnit : nil
            }
            .onChange(of: fuelType) {
                if !FuelGrade.choices(for: fuelType).contains(grade) { grade = .none }
            }
            .attachmentPickers(picker, drafts: $drafts) { img in
                Task { let r = await ReceiptOCR.scan(img); if r.total != nil { ocr = r } }
            }
            .navigationTitle(log == nil ? "Log Fuel" : "Edit Fuel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { commitEditing(then: save) }.disabled(vehicle == nil || (volume ?? 0) <= 0) }
            }
            .confirmationDialog("Delete this fill-up?", isPresented: $showDelete) {
                Button("Delete", role: .destructive) { if let log { context.delete(log) }; dismiss() }
            }
            .onAppear(perform: load)
            .task {
                guard autoCapture, !didAutoCapture else { return }
                didAutoCapture = true
                try? await Task.sleep(for: .milliseconds(450))
                picker.startCapture()
            }
        }
    }

    enum Field { case volume, price, total }

    private var calculated: Field? { target }

    private func amountRow(_ label: String, field: Field, value: Binding<Double?>,
                           format: FloatingPointFormatStyle<Double>.Currency) -> some View {
        LabeledContent {
            TextField("0.00", value: value, format: format)
                .decimalField().multilineTextAlignment(.trailing)
                .foregroundStyle(calculated == field ? Theme.accent : .primary)
        } label: { rowLabel(label, field: field) }
    }

    private func amountRow(_ label: String, field: Field, value: Binding<Double?>,
                           format: FloatingPointFormatStyle<Double>) -> some View {
        LabeledContent {
            TextField("0", value: value, format: format)
                .decimalField().multilineTextAlignment(.trailing)
                .foregroundStyle(calculated == field ? Theme.accent : .primary)
        } label: { rowLabel(label, field: field) }
    }

    private func rowLabel(_ label: String, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
            if calculated == field { Text("Calculated").font(.caption2).foregroundStyle(Theme.accent) }
        }
    }

    private func get(_ f: Field) -> Double? {
        switch f { case .volume: volume; case .price: price; case .total: total }
    }
    private func put(_ f: Field, _ v: Double?) {
        switch f { case .volume: volume = v; case .price: price = v; case .total: total = v }
    }

    /// Typing in a field marks it as entered and updates only the calculated field.
    /// Calculated values are written straight to state, so they never set off another calculation.
    private func binding(_ f: Field) -> Binding<Double?> {
        Binding(get: { get(f) }, set: { newValue in
            guard newValue != get(f) else { return }
            put(f, newValue)
            if let v = newValue, v > 0 { edited.insert(f) } else { edited.remove(f) }
            if f == target {
                // You typed over the calculated value: keep it, and recalculate the total instead
                // (or the price, if it was the total you typed). Pump gallons are never overridden.
                target = f == .total ? .price : .total
            } else if target == nil, edited.count >= 2 {
                target = [Field.volume, .price, .total].first { !edited.contains($0) }
            }
            if let t = target { edited.remove(t) }
            recalc()
        })
    }

    private func recalc() {
        guard let target = calculated else { return }
        let v = volume ?? 0, p = price ?? 0, t = total ?? 0
        switch target {
        case .total: if v > 0, p > 0 { total = (v * p * 100).rounded() / 100 }
        case .price: if v > 0, t > 0 { price = (t / v * 1000).rounded() / 1000 }
        case .volume: if p > 0, t > 0 { volume = (t / p * 1000).rounded() / 1000 }
        }
    }

    private func load() {
        guard vehicle == nil else { return }
        if let l = log {
            vehicle = l.vehicle; date = l.date; odometer = l.odometer
            volume = l.volume > 0 ? l.volume : nil; price = l.pricePerUnit > 0 ? l.pricePerUnit : nil
            total = l.totalCost > 0 ? l.totalCost : nil
            // Editing an old fill-up: volume and total are what the receipt says; price is derived.
            edited = Set([Field.total, .volume].filter { get($0) != nil })
            target = edited.count == 2 ? .price : nil
            fuelType = l.fuelType; grade = l.grade; isFull = l.isFullTank; missed = l.missedPrevious
            station = l.station; notes = l.notes
            stationAddress = l.stationAddress; latitude = l.latitude; longitude = l.longitude
            drafts = (l.attachments ?? []).map(DraftAttachment.init(existing:))
        } else {
            vehicle = preselected
            // Start from the last fill-up's fuel and grade. Its price is shown as a hint only,
            // so it never overrides what you type from today's receipt.
            if let last = preselected?.allFuel.max(by: { $0.date < $1.date }) {
                fuelType = last.fuelType
                grade = last.grade
                lastPrice = last.pricePerUnit > 0 ? last.pricePerUnit : nil
            }
        }
    }

    private func save() {
        guard let vehicle else { return }
        let l = log ?? FuelLog()
        let previousOdometer = log?.odometer
        if log == nil { context.insert(l) }
        let v = volume ?? 0
        let t = total ?? (v * (price ?? 0) * 100).rounded() / 100
        l.vehicle = vehicle; l.date = date; l.odometer = odometer ?? 0; l.volume = v
        l.totalCost = t
        l.pricePerUnit = price ?? (v > 0 ? (t / v * 1000).rounded() / 1000 : 0)
        l.fuelType = fuelType; l.grade = grade; l.isFullTank = isFull; l.missedPrevious = missed
        l.station = station; l.notes = notes
        l.stationAddress = stationAddress; l.latitude = latitude; l.longitude = longitude
        DraftAttachment.sync(drafts, current: l.attachments ?? [], context: context) { $0.fuel = l }
        if let o = odometer, o > 0, o != previousOdometer {
            vehicle.recordOdometer(o, date: date, source: "Fuel", in: context)
            NotificationManager.shared.checkMileage(for: vehicle)
        }
        dismiss()
    }
}

// MARK: - Expense

struct ExpenseEditView: View {
    var expense: Expense?
    var preselected: Vehicle?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ExpensePreset.name) private var presets: [ExpensePreset]

    @State private var vehicle: Vehicle?
    @State private var category: ExpenseCategory = .other
    @State private var title = ""
    @State private var date = Date.now
    @State private var amount: Double?
    @State private var vendor = ""
    @State private var vendorAddress = ""
    @State private var latitude = 0.0
    @State private var longitude = 0.0
    @State private var odometer: Double?
    @State private var notes = ""
    @State private var drafts: [DraftAttachment] = []
    @State private var picker = AttachmentPicker()
    @State private var ocr: ReceiptOCR.Result?
    @State private var showDelete = false

    var initialCategory: ExpenseCategory?
    var initialTitle = ""
    var autoCapture = false
    @State private var didAutoCapture = false

    init(expense: Expense? = nil, preselected: Vehicle? = nil, initialCategory: ExpenseCategory? = nil,
         initialTitle: String = "", autoCapture: Bool = false) {
        self.expense = expense
        self.preselected = preselected
        self.initialCategory = initialCategory
        self.initialTitle = initialTitle
        self.autoCapture = autoCapture
    }

    var body: some View {
        NavigationStack {
            Form {
                if !presets.isEmpty && expense == nil {
                    Section("Quick Add") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(presets) { p in
                                    Button {
                                        category = p.category; title = p.name
                                        if p.amount > 0 { amount = p.amount }
                                    } label: { Label(p.name, systemImage: p.category.symbol) }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
                Section {
                    VehiclePicker(selection: $vehicle)
                    Picker("Category", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    TextField("Description", text: $title)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    TextField("Amount", value: $amount, format: .number).decimalField()
                    TextField("Odometer (optional)", value: $odometer, format: .number).keyboardType(.numberPad)
                }
                Section("Where") {
                    PlaceFields(kind: PlaceKind.forExpense(category), namePrompt: "Paid to (business name)",
                                name: $vendor, address: $vendorAddress, latitude: $latitude, longitude: $longitude)
                }
                if let r = ocr {
                    Section { OCRSuggestion(result: r, currency: vehicle?.currencyCode ?? "USD", apply: {
                        if let t = r.total { amount = t }
                        if let d = r.date { date = d }
                        if let v = r.vendor, vendor.isEmpty { vendor = v }
                        ocr = nil
                    }, dismiss: { ocr = nil }) }
                }
                AttachmentsSection(drafts: $drafts, picker: picker)
                Section("Notes") { TextField("Notes", text: $notes, axis: .vertical) }
                if expense != nil {
                    Section { Button("Delete Expense", role: .destructive) { showDelete = true } }
                }
            }
            .attachmentPickers(picker, drafts: $drafts) { img in
                Task { let r = await ReceiptOCR.scan(img); if r.total != nil || r.date != nil { ocr = r } }
            }
            .navigationTitle(expense == nil ? "Log Expense" : "Edit Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { commitEditing(then: save) }.disabled(vehicle == nil) }
            }
            .confirmationDialog("Delete this expense?", isPresented: $showDelete) {
                Button("Delete", role: .destructive) { if let expense { context.delete(expense) }; dismiss() }
            }
            .onAppear(perform: load)
            .task {
                guard autoCapture, !didAutoCapture else { return }
                didAutoCapture = true
                try? await Task.sleep(for: .milliseconds(450))
                picker.startCapture()
            }
        }
    }

    private func load() {
        guard vehicle == nil else { return }
        if let e = expense {
            vehicle = e.vehicle; category = e.category; title = e.title; date = e.date; amount = e.amount
            vendor = e.vendor; vendorAddress = e.vendorAddress; latitude = e.latitude; longitude = e.longitude; odometer = e.odometer > 0 ? e.odometer : nil; notes = e.notes
            drafts = (e.attachments ?? []).map(DraftAttachment.init(existing:))
        } else {
            vehicle = preselected
            if let c = initialCategory {
                category = c
                title = initialTitle
                // Use the matching quick-add preset's price, e.g. a regular car wash.
                if let p = presets.first(where: { $0.category == c && $0.amount > 0 }) { amount = p.amount; if title.isEmpty { title = p.name } }
            }
        }
    }

    private func save() {
        guard let vehicle else { return }
        let e = expense ?? Expense()
        let previousOdometer = expense?.odometer
        if expense == nil { context.insert(e) }
        e.vehicle = vehicle; e.category = category; e.title = title; e.date = date
        e.amount = amount ?? 0; e.vendor = vendor; e.vendorAddress = vendorAddress; e.latitude = latitude; e.longitude = longitude; e.odometer = odometer ?? 0; e.notes = notes
        DraftAttachment.sync(drafts, current: e.attachments ?? [], context: context) { $0.expense = e }
        if let o = odometer, o > 0, o != previousOdometer {
            vehicle.recordOdometer(o, date: date, source: "Expense", in: context)
            NotificationManager.shared.checkMileage(for: vehicle)
        }
        dismiss()
    }
}
