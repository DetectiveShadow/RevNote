import SwiftUI
import SwiftData
import Charts

struct VehicleDetailView: View {
    @Bindable var vehicle: Vehicle
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false
    @State private var showOdometer = false
    @State private var showDeleteConfirm = false
    @State private var showReport = false
    @State private var editingEntry: LogEntry?
    @State private var timelineKind: EntryKind?
    @State private var renaming = false
    @State private var nickname = ""

    private var cur: String { vehicle.currencyCode }
    private var unit: DistanceUnit { vehicle.distanceUnit }
    private var cal: Calendar { Calendar.current }
    private var yearStart: Date { cal.date(from: cal.dateComponents([.year], from: .now))! }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                hero
                VStack(spacing: 14) {
                    odometerCard
                    quickTiles
                    spendCard
                    countsGrid
                    detailsCard
                    if let p = FactoryCatalog.profile(for: vehicle) {
                        FactoryPlanLink(vehicle: vehicle, profile: p).buttonStyle(.plain).rnCard(padding: 14, radius: 18)
                    }
                    if let term = vehicle.extendedWarranty {
                        WarrantyRow(status: WarrantyStatus(term: term, vehicle: vehicle)).rnCard()
                    }
                    appointmentsCard
                    maintenanceCard
                    modsCard
                    timeline
                    odometerChart
                    manageCard
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 28)
        }
        .background(Theme.bg)
        .ignoresSafeArea(edges: .top)
        .navigationTitle(vehicle.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) { Text("") }
            ToolbarItem(placement: .topBarTrailing) { AddEntryMenu(vehicle: vehicle) }
            ToolbarItem(placement: .topBarTrailing) { Button("Edit") { showEdit = true } }
        }
        .sheet(isPresented: $showEdit) { VehicleEditView(vehicle: vehicle) }
        .alert(vehicle.name.isEmpty ? "Add a Nickname" : "Nickname", isPresented: $renaming) {
            TextField("e.g. The Jeep", text: $nickname)
            Button("Save") { vehicle.name = nickname.trimmingCharacters(in: .whitespacesAndNewlines) }
            if !vehicle.name.isEmpty { Button("Remove Nickname", role: .destructive) { vehicle.name = "" } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Without one, it shows as \(vehicle.subtitle).")
        }
        .sheet(isPresented: $showOdometer) { OdometerUpdateView(vehicle: vehicle) }
        .sheet(isPresented: $showReport) {
            NavigationStack { ReportExportView(config: .serviceHistory(for: vehicle)) }
        }
        .sheet(item: $editingEntry) { e in EntryEditSheet(entry: e) }
        .confirmationDialog("Delete \(vehicle.displayName)?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete Permanently", role: .destructive) {
                context.delete(vehicle)
                dismiss()
            }
        } message: {
            Text("All services, fuel logs, expenses, documents and receipts for this vehicle will be removed. Consider marking it Retired instead.")
        }
    }

    // MARK: Hero

    private var hero: some View {
        Color.clear
            .frame(height: 320)
            .overlay {
                if let d = vehicle.photoData, let img = UIImage(data: d) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(colors: [Theme.accent.opacity(0.55), Theme.bg], startPoint: .top, endPoint: .bottom)
                        Image(systemName: vehicle.kind.symbol).font(.system(size: 90, weight: .light)).foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom).frame(height: 130)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, Theme.bg.opacity(0.85), Theme.bg], startPoint: .top, endPoint: .bottom).frame(height: 150)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    if vehicle.isRetired { Chip(text: "Retired", symbol: "archivebox", tint: .secondary) }
                    Button { nickname = vehicle.name; renaming = true } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(vehicle.displayName).font(.system(.largeTitle, design: .rounded).bold()).lineLimit(1).minimumScaleFactor(0.6)
                                .foregroundStyle(.primary)
                            Image(systemName: vehicle.name.isEmpty ? "tag" : "pencil").font(.headline).foregroundStyle(Theme.accent)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(vehicle.name.isEmpty ? "Add a nickname" : "Change nickname")
                    Text([vehicle.name.isEmpty ? nil : vehicle.subtitle,
                          vehicle.plate.isEmpty ? nil : vehicle.plate.uppercased()]
                        .compactMap { $0 }.joined(separator: "  ·  "))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20).padding(.bottom, 4)
            }
            .clipped()
    }

    // MARK: Cards

    private var odometerCard: some View {
        let last = (vehicle.odometerReadings ?? []).max { $0.date < $1.date }
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Caption(text: "Odometer", symbol: "gauge.with.needle")
                ValueUnit(value: Fmt.number(vehicle.odometer), unit: unit.abbr, size: 36)
                if let last {
                    Text("Last updated from \(last.source.lowercased()) · \(Fmt.date(last.date))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let driven = vehicle.drivenSincePurchase {
                    Text("\(Fmt.distance(driven, unit)) driven since you bought it"
                         + (vehicle.purchaseDate.map { " on \(Fmt.date($0))" } ?? "")
                         + " (\(Fmt.distance(vehicle.purchaseOdometer, unit)) at purchase)")
                        .font(.caption.weight(.medium)).foregroundStyle(Theme.accent)
                }
            }
            Spacer()
            Button { showOdometer = true } label: {
                Image(systemName: "pencil").font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .background(Theme.accent.opacity(0.15), in: Circle())
            }
            .accessibilityLabel("Update odometer")
        }
        .rnCard()
    }

    private var quickTiles: some View {
        let stats = FuelStats.compute(vehicle.allFuel, unit: unit)
        let s = VehicleSummary.make(vehicle)
        let latest = stats.points.last?.distancePerUnit
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Caption(text: "Fuel Economy", symbol: "fuelpump")
                if let avg = stats.average {
                    let parts = stats.label(for: avg).split(separator: " ", maxSplits: 1).map(String.init)
                    ValueUnit(value: parts.first ?? "", unit: parts.count > 1 ? parts[1] : "", size: 24)
                    if let latest {
                        let better = unit == .miles || stats.isElectric ? latest >= avg : latest >= avg
                        Label("Last: \(stats.label(for: latest))", systemImage: better ? "arrow.up.right" : "arrow.down.right")
                            .font(.caption2).foregroundStyle(better ? Theme.ok : Theme.warn)
                    }
                } else {
                    Text("—").font(.title2.bold())
                    Text("Log two full fill-ups").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .rnCard(padding: 14, radius: 18)
            VStack(alignment: .leading, spacing: 6) {
                Caption(text: "Cost per \(unit.abbr)", symbol: "speedometer")
                if let c = s.costPerDistance {
                    MoneyText(amount: c, currency: cur, size: 24)
                    Text("all time, \(Fmt.distance(s.distanceDriven, unit)) logged").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    Text("—").font(.title2.bold())
                    Text("Needs odometer readings").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .rnCard(padding: 14, radius: 18)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var spendCard: some View {
        let ytd = VehicleSummary.make(vehicle, from: yearStart)
        let lastYear = VehicleSummary.make(vehicle, from: cal.date(byAdding: .year, value: -1, to: yearStart)!,
                                           to: cal.date(byAdding: .year, value: -1, to: .now)!)
        let all = VehicleSummary.make(vehicle)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(text: "Spent This Year", symbol: "dollarsign.circle")
                    MoneyText(amount: ytd.totalCost, currency: cur, size: 32)
                }
                Spacer()
                ChangeBadge(current: ytd.totalCost, previous: lastYear.totalCost, label: "vs last year")
            }
            ShareBar(parts: [(ytd.serviceCost, Theme.service), (ytd.fuelCost, Theme.fuel), (ytd.expenseCost, Theme.expense)])
            HStack(spacing: 14) {
                legend("Service", ytd.serviceCost, Theme.service)
                legend("Fuel", ytd.fuelCost, Theme.fuel)
                legend("Other", ytd.expenseCost, Theme.expense)
            }
            Text("All time: \(Fmt.money(all.totalCost, cur))").font(.caption).foregroundStyle(.secondary)
        }
        .rnCard()
    }

    private func legend(_ name: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) { Circle().fill(color).frame(width: 6, height: 6); Text(name) }
                .font(.caption2).foregroundStyle(.secondary)
            Text(Fmt.money(value, cur)).font(.caption.weight(.semibold).monospacedDigit())
        }
    }

    private var countsGrid: some View {
        let overdue = vehicle.allSchedules.filter { $0.status == .overdue }.count
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            countTile("Service", vehicle.allServices.count, "entries", "wrench.and.screwdriver.fill", Theme.service, badge: overdue) {
                LogListView(fixedVehicle: vehicle, initialKind: .service)
            }
            countTile("Fuel", vehicle.allFuel.count, "fill-ups", "fuelpump.fill", Theme.fuel) {
                LogListView(fixedVehicle: vehicle, initialKind: .fuel)
            }
            countTile("Expenses", vehicle.allExpenses.count, "entries", "creditcard.fill", Theme.expense) {
                LogListView(fixedVehicle: vehicle, initialKind: .expense)
            }
            countTile("Documents", vehicle.allDocuments.count, "stored", "folder.fill", Color(red: 0.95, green: 0.45, blue: 0.6)) {
                DocumentsView(vehicle: vehicle)
            }
        }
    }

    private func countTile<D: View>(_ title: String, _ n: Int, _ caption: String, _ symbol: String, _ color: Color,
                                    badge: Int = 0, @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: symbol).foregroundStyle(color)
                }
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(n)").font(.system(size: 28, weight: .bold, design: .rounded))
                        Text(caption).font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if badge > 0 {
                        Text("\(badge)").font(.caption.bold()).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(Theme.alert, in: RoundedRectangle(cornerRadius: 7))
                            .accessibilityLabel("\(badge) overdue")
                    }
                }
            }
            .rnCard(padding: 14, radius: 18)
        }
        .buttonStyle(.plain)
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Vehicle Details").font(.headline)
                Spacer()
                Button { showEdit = true } label: { Image(systemName: "pencil") }.accessibilityLabel("Edit vehicle")
            }
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                      alignment: .leading, spacing: 12) {
                detail("Make", vehicle.make, "building.2")
                detail("Model", vehicle.model, "car")
                detail("Year", String(vehicle.year), "calendar")
                detail("Type", vehicle.kind.label, vehicle.kind.symbol)
                if !vehicle.color.isEmpty { detail("Color", vehicle.color, "paintpalette") }
                if !vehicle.engine.isEmpty { detail("Engine", vehicle.engine, "engine.combustion") }
                if let d = vehicle.purchaseDate { detail("Purchased", Fmt.date(d), "tag") }
                if vehicle.purchasePrice > 0 { detail("Price", Fmt.money(vehicle.purchasePrice, cur), "banknote") }
            }
            if !vehicle.vin.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(text: "VIN", symbol: "barcode")
                    Text(vehicle.vin).font(.system(.subheadline, design: .monospaced).weight(.semibold)).textSelection(.enabled)
                }
            }
            Divider()
            VStack(spacing: 0) {
                linkRow("Full spec sheet", "list.bullet.clipboard") { SpecSheetView(vehicle: vehicle) }
                linkRow("Ask the assistant", "sparkles") { AssistantView(vehicle: vehicle) }
                linkRow("Find repair shops nearby", "map") { NearbyShopsView() }
                Button { showReport = true } label: {
                    rowLabel("Service History Report (PDF)", "doc.richtext")
                }
                .buttonStyle(.plain)
            }
        }
        .rnCard()
    }

    private func detail(_ title: String, _ value: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Caption(text: title, symbol: symbol)
            Text(value.isEmpty ? "—" : value).font(.subheadline.weight(.semibold)).lineLimit(1)
        }
    }

    private func linkRow<D: View>(_ title: String, _ symbol: String, @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) { rowLabel(title, symbol) }.buttonStyle(.plain)
    }

    private func rowLabel(_ title: String, _ symbol: String) -> some View {
        HStack {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 24)
            Text(title).font(.subheadline)
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    @State private var booking = false
    @State private var editingAppointment: Appointment?

    private var appointmentsCard: some View {
        let upcoming = vehicle.allAppointments.filter(\.isUpcoming).sorted { $0.date < $1.date }
        return VStack(alignment: .leading, spacing: 12) {
            Label("Appointments", systemImage: "calendar").font(.headline)
            if upcoming.isEmpty { Text("Nothing booked.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(upcoming) { a in
                Button { editingAppointment = a } label: { AppointmentRow(appointment: a, showVehicle: false) }.buttonStyle(.plain)
            }
            Button { booking = true } label: {
                Label("Book Appointment", systemImage: "plus").font(.subheadline.weight(.semibold))
            }
        }
        .rnCard()
        .sheet(isPresented: $booking) { AppointmentEditView(appointment: nil, preselected: vehicle) }
        .sheet(item: $editingAppointment) { AppointmentEditView(appointment: $0) }
    }

    private var maintenanceCard: some View {
        let items = vehicle.allSchedules.sorted { ($0.status, $0.lifeLeft) < ($1.status, $1.lifeLeft) }
        return VStack(alignment: .leading, spacing: 12) {
            Label("Maintenance", systemImage: "bell.badge").font(.headline)
            if items.isEmpty { Text("No maintenance schedules yet.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(items) { s in
                NavigationLink { ScheduleEditView(schedule: s, vehicle: vehicle) } label: { ScheduleLifeRow(schedule: s) }
                    .buttonStyle(.plain)
            }
            NavigationLink { ScheduleEditView(schedule: nil, vehicle: vehicle) } label: {
                Label("Add Schedule", systemImage: "plus").font(.subheadline.weight(.semibold))
            }
        }
        .rnCard()
    }

    @State private var addingMod = false

    /// Aftermarket upgrades (lift, wheels, lights…), kept apart from maintenance.
    private var modsCard: some View {
        let mods = vehicle.allServices.filter { $0.category == .modification }.sorted { $0.date > $1.date }
        let total = mods.reduce(0) { $0 + $1.totalCost }
        let currency = vehicle.currencyCode
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Mods & Upgrades", systemImage: ServiceCategory.modification.symbol).font(.headline)
                Spacer()
                if !mods.isEmpty {
                    Text("\(mods.count) · \(Fmt.money(total, currency))").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            if mods.isEmpty {
                Text("Track aftermarket upgrades like a lift, wheels and tires, lights or a winch, separately from maintenance.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(mods.prefix(6)) { m in
                Button { editingEntry = m.entry } label: {
                    HStack(spacing: 12) {
                        Image(systemName: ServiceCategory.modification.symbol)
                            .foregroundStyle(ServiceCategory.modification.color)
                            .frame(width: 34, height: 34)
                            .background(ServiceCategory.modification.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                            let who = m.isDIY ? "DIY" : (m.vendor.isEmpty ? m.shopName : m.vendor)
                            Text([Fmt.date(m.date), who].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(Fmt.money(m.totalCost, currency)).font(.subheadline.weight(.semibold))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if mods.count > 6 {
                NavigationLink("See all \(mods.count) mods") { LogListView(fixedVehicle: vehicle, initialKind: .service) }
                    .font(.subheadline.weight(.semibold))
            }
            Button { addingMod = true } label: {
                Label("Add Mod", systemImage: "plus").font(.subheadline.weight(.semibold))
            }
            .sheet(isPresented: $addingMod) { ServiceEditView(preselected: vehicle, initialCategory: .modification) }
        }
        .rnCard()
    }

    // MARK: Timeline

    private var timeline: some View {
        let all = vehicle.entries()
        let entries = all.filter { timelineKind == nil || $0.kind == timelineKind }
        let latestService: [ServiceCategory: Date] = Dictionary(grouping: vehicle.allServices, by: \.category)
            .mapValues { $0.map(\.date).max() ?? .distantPast }
        return VStack(alignment: .leading, spacing: 12) {
            Label("Timeline", systemImage: "point.topleft.down.to.point.bottomright.curvepath").font(.headline)
            Picker("Show", selection: $timelineKind) {
                Text("All").tag(EntryKind?.none)
                ForEach(EntryKind.allCases) { Text($0 == .expense ? "Expenses" : $0.label).tag(EntryKind?.some($0)) }
            }
            .pickerStyle(.segmented)
            if entries.isEmpty {
                Text("No entries yet. Tap + to log a service, fill-up or expense.").font(.subheadline).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(Array(entries.prefix(40).enumerated()), id: \.element.id) { i, e in
                    let schedule: MaintenanceSchedule? = {
                        guard e.kind == .service,
                              let cat = ServiceCategory.allCases.first(where: { $0.label == e.category }),
                              latestService[cat] == e.date else { return nil }
                        return vehicle.allSchedules.first { $0.category == cat }
                    }()
                    TimelineItem(entry: e, schedule: schedule, isLast: i == min(entries.count, 40) - 1)
                        .contentShape(Rectangle())
                        .onTapGesture { editingEntry = e }
                }
            }
            if entries.count > 40 {
                NavigationLink("See all \(entries.count) entries") { LogListView(fixedVehicle: vehicle, initialKind: timelineKind) }
                    .font(.subheadline.weight(.semibold))
            }
        }
        .rnCard()
    }

    @ViewBuilder private var odometerChart: some View {
        let readings = (vehicle.odometerReadings ?? []).sorted { $0.date < $1.date }
        if readings.count > 1 {
            VStack(alignment: .leading, spacing: 10) {
                Label("Odometer History", systemImage: "chart.xyaxis.line").font(.headline)
                Chart(readings) { r in
                    AreaMark(x: .value("Date", r.date), y: .value("Odometer", r.value))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", r.date), y: .value("Odometer", r.value))
                        .foregroundStyle(Theme.accent)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 140)
            }
            .rnCard()
        }
    }

    private var manageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Retired (Sold or Decommissioned)", isOn: $vehicle.isRetired)
            Divider()
            Button("Delete Vehicle and All Records", role: .destructive) { showDeleteConfirm = true }
        }
        .rnCard()
    }
}

/// One stop on the vehicle timeline: a colored rail, a date and odometer header, and a card.
struct TimelineItem: View {
    let entry: LogEntry
    let schedule: MaintenanceSchedule?
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle().fill(entry.tint).frame(width: 9, height: 9)
                    .shadow(color: entry.tint.opacity(0.8), radius: 3)
                    .padding(.top, 4)
                if !isLast {
                    Rectangle().fill(entry.tint.opacity(0.35)).frame(width: 2)
                }
            }
            .frame(width: 10)
            VStack(alignment: .leading, spacing: 6) {
                Text(header).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: entry.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(entry.tint)
                            .frame(width: 26, height: 26)
                            .background(entry.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        Text(entry.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(Fmt.money(entry.amount, entry.currency)).font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    if let s = schedule {
                        HStack {
                            Text(s.remainingText).font(.caption2).foregroundStyle(.secondary)
                            Spacer()
                        }
                        LifeBar(remaining: s.lifeLeft, tint: s.statusColor == Theme.ok ? entry.tint : s.statusColor, height: 6)
                    }
                }
                .padding(12)
                .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.bottom, 14)
        }
    }

    private var header: String {
        var s = entry.date.formatted(.dateTime.month(.abbreviated).day().year()).uppercased()
        if entry.odometer > 0 { s += " · \(Fmt.distance(entry.odometer, entry.distanceUnit).uppercased())" }
        if !entry.vendor.isEmpty { s += " · \(entry.vendor)" }
        return s
    }
}

// MARK: - Service detail

/// A service record at a glance: life-left gauge, key facts and a receipt-style cost breakdown.
struct ServiceDetailView: View {
    let record: ServiceRecord
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false

    var body: some View {
        Group {
            if record.isDeleted || record.modelContext == nil {
                Color.clear.onAppear { dismiss() }
            } else {
                content
            }
        }
        .background(Theme.bg)
        .navigationTitle(record.category.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            ToolbarItem(placement: .primaryAction) { Button("Edit") { showEdit = true } }
        }
        .sheet(isPresented: $showEdit) { ServiceEditView(record: record) }
    }

    private var cur: String { record.vehicle?.currencyCode ?? "USD" }
    private var unit: DistanceUnit { record.vehicle?.distanceUnit ?? .miles }

    /// The schedule this service resets, if this is the most recent service of its category.
    private var schedule: MaintenanceSchedule? {
        guard let v = record.vehicle else { return nil }
        let latest = v.allServices.filter { $0.category == record.category }.map(\.date).max()
        guard latest == record.date else { return nil }
        return v.allSchedules.first { $0.category == record.category }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                facts
                receipt
                if !record.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Caption(text: "Notes", symbol: "note.text")
                        Text(record.notes).font(.subheadline)
                    }
                    .rnCard()
                }
                if let a = record.attachments, !a.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Caption(text: "Receipts & Photos", symbol: "paperclip")
                        AttachmentGallery(attachments: a)
                    }
                    .rnCard()
                }
            }
            .padding()
        }
    }

    private var header: some View {
        let color = record.category.color
        return VStack(spacing: 10) {
            if let s = schedule {
                ZStack {
                    LifeGauge(remaining: s.lifeLeft, tint: s.status == .ok ? color : s.statusColor)
                        .frame(width: 210, height: 210)
                    VStack(spacing: 2) {
                        Image(systemName: record.category.symbol).font(.system(size: 30, weight: .semibold)).foregroundStyle(color)
                        ValueUnit(value: "\(Int((s.lifeLeft * 100).rounded()))", unit: "%", size: 36)
                        Text("life left").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 8)
                HStack(spacing: 0) {
                    if let o = s.nextOdometer {
                        let left = o - (record.vehicle?.odometer ?? 0)
                        VStack(spacing: 0) {
                            ValueUnit(value: Fmt.number(abs(left)), unit: unit.abbr, size: 20)
                                .foregroundStyle(left < 0 ? Theme.alert : Theme.ok)
                            Text(left < 0 ? "over" : "to go").font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if let d = s.nextDate {
                        let months = cal.dateComponents([.month], from: .now, to: d).month ?? 0
                        VStack(spacing: 0) {
                            ValueUnit(value: "\(abs(months))", unit: abs(months) == 1 ? "month" : "months", size: 20)
                                .foregroundStyle(d < .now ? Theme.alert : Theme.service)
                            Text(d < .now ? "overdue" : "until due").font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.top, -56)
            } else {
                Image(systemName: record.category.symbol)
                    .font(.system(size: 40, weight: .semibold)).foregroundStyle(color)
                    .frame(width: 96, height: 96)
                    .background(color.opacity(0.15), in: Circle())
                    .shadow(color: color.opacity(0.4), radius: 16)
                    .padding(.top, 8)
            }
            Text(record.displayTitle).font(.system(.title2, design: .rounded).bold()).multilineTextAlignment(.center)
            if let v = record.vehicle { Text(v.displayName).font(.subheadline).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity)
        .rnCard()
    }

    private var cal: Calendar { Calendar.current }

    private var facts: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            fact("Cost", "dollarsign.circle") { MoneyText(amount: record.totalCost, currency: cur, size: 22) }
            fact("Date", "calendar") {
                VStack(alignment: .leading, spacing: 0) {
                    Text(record.date.formatted(.dateTime.month(.abbreviated).day())).font(.system(size: 22, weight: .bold, design: .rounded))
                    Text(record.date.formatted(.dateTime.year())).font(.caption2).foregroundStyle(.secondary)
                }
            }
            fact("Odometer", "gauge.with.needle") {
                ValueUnit(value: record.odometer > 0 ? Fmt.number(record.odometer) : "—", unit: record.odometer > 0 ? unit.abbr : "", size: 22)
            }
            fact("Performed by", record.isDIY ? "person.fill" : "building.2") {
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.isDIY ? "Done myself" : (record.vendor.isEmpty ? (record.shopName.isEmpty ? "—" : record.shopName) : record.vendor))
                        .font(.system(size: 17, weight: .bold, design: .rounded)).lineLimit(2).minimumScaleFactor(0.7)
                    if record.isDIY {
                        let store = [record.vendor, record.shopName].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !store.isEmpty {
                            Text("Parts from \(store)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    } else if !record.vendor.isEmpty, !record.shopName.isEmpty {
                        Text(record.shopName).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if !record.shopAddress.isEmpty {
                        if let url = URL(string: "maps://?q=\(record.shopAddress.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
                            Link(destination: url) {
                                Label(record.shopAddress, systemImage: "mappin.and.ellipse").font(.caption).lineLimit(3)
                            }
                        }
                    }
                }
            }
        }
    }

    private func fact<V: View>(_ title: String, _ symbol: String, @ViewBuilder value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Caption(text: title, symbol: symbol)
            value()
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .rnCard(padding: 14, radius: 18)
    }

    /// Paper-receipt style breakdown of parts and labor.
    private var receipt: some View {
        let usages = record.partUsages ?? []
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cost Breakdown").font(.headline)
                    Text(Fmt.date(record.date)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "receipt").font(.title3).foregroundStyle(.secondary)
            }
            ForEach(usages) { u in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(u.part?.name ?? u.partName).font(.subheadline.weight(.medium))
                        if u.quantity != 1 {
                            Text("Qty \(Fmt.number(u.quantity, digits: 2)) · \(Fmt.money(u.unitCost, cur)) each")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text(Fmt.money(u.quantity * u.unitCost, cur)).font(.subheadline.monospacedDigit())
                }
            }
            if record.cost > 0 || usages.isEmpty {
                HStack {
                    Text(usages.isEmpty ? (record.isDIY ? "Supplies" : "Service") : (record.isDIY ? "Other supplies" : "Labor & service"))
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Text(Fmt.money(record.cost, cur)).font(.subheadline.monospacedDigit())
                }
            }
            DashedLine()
            HStack(alignment: .firstTextBaseline) {
                Text("Total").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                MoneyText(amount: record.totalCost, currency: cur, size: 26)
            }
        }
        .padding(18)
        .padding(.bottom, 10)
        .foregroundStyle(.black)
        .background(Theme.paper, in: ReceiptShape())
        .environment(\.colorScheme, .light)
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
    }
}

/// Opens the editor for an existing log entry by looking up its model.
struct EntryEditSheet: View {
    let entry: LogEntry
    @Environment(\.modelContext) private var context
    var body: some View {
        switch entry.kind {
        case .service:
            if let m = context.model(for: entry.id) as? ServiceRecord { NavigationStack { ServiceDetailView(record: m) } }
        case .fuel:
            if let m = context.model(for: entry.id) as? FuelLog { FuelEditView(log: m) }
        case .expense:
            if let m = context.model(for: entry.id) as? Expense { ExpenseEditView(expense: m) }
        }
    }
}

struct OdometerUpdateView: View {
    let vehicle: Vehicle
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var value: Double?
    @State private var date = Date.now
    var body: some View {
        NavigationStack {
            Form {
                TextField("Odometer (\(vehicle.distanceUnit.abbr))", value: $value, format: .number).keyboardType(.numberPad)
                DatePicker("Date", selection: $date, displayedComponents: .date)
                Text("Current: \(Fmt.distance(vehicle.odometer, vehicle.distanceUnit))").foregroundStyle(.secondary)
            }
            .navigationTitle("Update Odometer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commitEditing {
                        if let v = value {
                            vehicle.recordOdometer(v, date: date, source: "Manual", in: context)
                            NotificationManager.shared.checkMileage(for: vehicle)
                        }
                        dismiss()
                    } }
                    .disabled(value == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
