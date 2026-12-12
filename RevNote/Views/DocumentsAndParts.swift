import SwiftUI
import SwiftData
import MapKit

// MARK: - Documents

struct DocumentsView: View {
    let vehicle: Vehicle
    @Environment(\.modelContext) private var context
    @State private var editing: VehicleDocument?
    @State private var adding = false

    var body: some View {
        List {
            ForEach(vehicle.allDocuments.sorted { $0.createdAt > $1.createdAt }) { d in
                Button { editing = d } label: {
                    HStack {
                        Image(systemName: d.type.symbol).foregroundStyle(.tint).frame(width: 28)
                        VStack(alignment: .leading) {
                            Text(d.title.isEmpty ? d.type.label : d.title).foregroundStyle(.primary)
                            if let e = d.expiryDate {
                                Text(e < .now ? "Expired \(Fmt.date(e))" : "Expires \(Fmt.date(e))")
                                    .font(.caption).foregroundStyle(e < .now ? .red : .secondary)
                            }
                        }
                        Spacer()
                        if let n = d.attachments?.count, n > 0 {
                            Label("\(n)", systemImage: "paperclip").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onDelete { idx in
                let sorted = vehicle.allDocuments.sorted { $0.createdAt > $1.createdAt }
                idx.forEach { context.delete(sorted[$0]) }
            }
        }
        .overlay {
            if vehicle.allDocuments.isEmpty {
                EmptyStateView(title: "No Documents", message: "Store insurance cards, registration, warranties and more.", symbol: "folder")
            }
        }
        .navigationTitle("Documents")
        .toolbar { Button { adding = true } label: { Image(systemName: "plus") } }
        .sheet(item: $editing) { DocumentEditView(document: $0, vehicle: vehicle) }
        .sheet(isPresented: $adding) { DocumentEditView(document: nil, vehicle: vehicle) }
    }
}

struct DocumentEditView: View {
    let document: VehicleDocument?
    let vehicle: Vehicle
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var type: DocumentType
    @State private var picker = AttachmentPicker()

    init(document: VehicleDocument?, vehicle: Vehicle, initialType: DocumentType = .other) {
        self.document = document
        self.vehicle = vehicle
        _type = State(initialValue: document?.type ?? initialType)
    }
    @State private var hasExpiry = false
    @State private var expiry = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var remind = true
    @State private var notes = ""
    @State private var drafts: [DraftAttachment] = []

    /// Insurance cards and manuals have their own screens.
    private var types: [DocumentType] { DocumentType.allCases.filter { ![.insurance, .manual].contains($0) || $0 == type } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $type) { ForEach(types) { Text($0.label).tag($0) } }
                    TextField("Title", text: $title)
                    Toggle(type == .registration ? "Has Expiration Date" : "Has Expiry Date", isOn: $hasExpiry)
                    if hasExpiry {
                        DatePicker("Expires", selection: $expiry, displayedComponents: .date)
                        Toggle("Remind Me 2 Weeks Before", isOn: $remind)
                    }
                }
                AttachmentsSection(drafts: $drafts, picker: picker, title: "Photos & Files")
                Section("Notes") { TextField("Notes", text: $notes, axis: .vertical) }
            }
            .attachmentPickers(picker, drafts: $drafts)
            .navigationTitle(document == nil ? "Add \(type.label)" : type.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { commitEditing(then: save) } }
            }
            .onAppear {
                guard let d = document else { return }
                title = d.title; type = d.type; hasExpiry = d.expiryDate != nil; expiry = d.expiryDate ?? expiry
                remind = d.remindBeforeExpiry; notes = d.notes
                drafts = (d.attachments ?? []).map(DraftAttachment.init(existing:))
            }
        }
    }

    private func save() {
        let d = document ?? VehicleDocument()
        if document == nil { context.insert(d); d.vehicle = vehicle }
        d.title = title; d.type = type; d.expiryDate = hasExpiry ? expiry : nil
        d.remindBeforeExpiry = remind; d.notes = notes
        if d.title.isEmpty { d.title = type.label }
        // A registration card's expiry is the vehicle's registration date (dashboard, reminder, PDFs).
        if type == .registration, hasExpiry, expiry >= (vehicle.registrationExpires ?? .distantPast) {
            vehicle.registrationExpires = expiry
        }
        DraftAttachment.sync(drafts, current: d.attachments ?? [], context: context) { $0.document = d }
        NotificationManager.shared.rescheduleAll(context)
        dismiss()
    }
}

// MARK: - Parts inventory

struct PartsInventoryView: View {
    @Query(sort: \Part.name) private var parts: [Part]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Part?
    @State private var adding = false

    var body: some View {
        List {
            if !parts.isEmpty {
                Section {
                    LabeledContent("Inventory Value", value: Fmt.money(parts.reduce(0) { $0 + $1.quantity * $1.unitCost }))
                }
            }
            ForEach(parts) { p in
                Button { editing = p } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(p.name).foregroundStyle(.primary)
                            Text([p.brand, p.partNumber].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text("\(Fmt.number(p.quantity, digits: 1)) on hand")
                                .font(.subheadline).foregroundStyle(p.quantity <= 0 ? .red : .primary)
                            Text("\(Fmt.money(p.unitCost)) each").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onDelete { $0.forEach { context.delete(parts[$0]) } }
        }
        .overlay {
            if parts.isEmpty {
                EmptyStateView(title: "No Parts", message: "Log parts when you buy them, then use them in services so costs fill in automatically.", symbol: "shippingbox")
            }
        }
        .navigationTitle("Parts")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            ToolbarItem(placement: .primaryAction) { Button { adding = true } label: { Image(systemName: "plus") } }
        }
        .sheet(item: $editing) { PartEditView(part: $0) }
        .sheet(isPresented: $adding) { PartEditView(part: nil) }
    }
}

struct PartEditView: View {
    let part: Part?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var brand = ""
    @State private var number = ""
    @State private var qty: Double = 1
    @State private var unitCost: Double?
    @State private var vendor = ""
    @State private var date = Date.now
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name (e.g. Oil filter)", text: $name)
                TextField("Brand", text: $brand)
                TextField("Part number", text: $number)
                Stepper("Quantity: \(Fmt.number(qty, digits: 1))", value: $qty, in: 0...999, step: 1)
                TextField("Cost per unit", value: $unitCost, format: .number).decimalField()
                TextField("Bought from", text: $vendor)
                DatePicker("Purchased", selection: $date, displayedComponents: .date)
                TextField("Notes", text: $notes, axis: .vertical)
                if let used = part?.usages, !used.isEmpty {
                    Section("Used In") {
                        ForEach(used) { u in
                            Text("\(u.service?.displayTitle ?? "Service") · \(u.service.map { Fmt.date($0.date) } ?? "") · ×\(Fmt.number(u.quantity))")
                                .font(.footnote)
                        }
                    }
                }
            }
            .navigationTitle(part == nil ? "New Part" : "Edit Part")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commitEditing {
                        let p = part ?? Part()
                        if part == nil { context.insert(p) }
                        p.name = name; p.brand = brand; p.partNumber = number; p.quantity = qty
                        p.unitCost = unitCost ?? 0; p.vendor = vendor; p.purchaseDate = date; p.notes = notes
                        dismiss()
                    } }
                    .disabled(name.isEmpty)
                }
            }
            .onAppear {
                guard let p = part else { return }
                name = p.name; brand = p.brand; number = p.partNumber; qty = p.quantity
                unitCost = p.unitCost; vendor = p.vendor; date = p.purchaseDate; notes = p.notes
            }
        }
    }
}

// MARK: - Nearby repair shops

struct NearbyShopsView: View {
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var results: [MKMapItem] = []
    @State private var region: MKCoordinateRegion?
    @State private var selection: MKMapItem?
    @State private var locationManager = CLLocationManager()

    var body: some View {
        VStack(spacing: 0) {
            Map(position: $position, selection: $selection) {
                UserAnnotation()
                ForEach(results, id: \.self) { item in
                    Marker(item.name ?? "Shop", systemImage: "wrench.and.screwdriver", coordinate: item.placemark.coordinate)
                        .tag(item)
                }
            }
            .onMapCameraChange(frequency: .onEnd) { ctx in region = ctx.region }
            .frame(height: 300)
            List(results, id: \.self) { item in
                Button {
                    item.openInMaps()
                } label: {
                    VStack(alignment: .leading) {
                        Text(item.name ?? "Repair shop").foregroundStyle(.primary)
                        Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .overlay {
                if results.isEmpty { ContentUnavailableView("Search this area", systemImage: "map", description: Text("Tap Search to find auto repair shops in the visible map area.")) }
            }
        }
        .navigationTitle("Repair Shops")
        .toolbar { Button("Search", action: search) }
        .onAppear { locationManager.requestWhenInUseAuthorization() }
    }

    private func search() {
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = "auto repair"
        req.resultTypes = .pointOfInterest
        if let region { req.region = region }
        MKLocalSearch(request: req).start { resp, _ in
            results = resp?.mapItems ?? []
        }
    }
}
