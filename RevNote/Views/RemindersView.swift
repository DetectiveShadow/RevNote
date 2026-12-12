import SwiftUI
import SwiftData

struct RemindersView: View {
    @Query private var schedules: [MaintenanceSchedule]
    @Query private var documents: [VehicleDocument]
    @Query(filter: #Predicate<Vehicle> { !$0.isRetired }, sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @Query(sort: \Appointment.date) private var appointments: [Appointment]
    @State private var notificationsAllowed: Bool?
    @State private var booking = false
    @State private var editingAppointment: Appointment?

    var body: some View {
        NavigationStack {
            List {
                if notificationsAllowed == false {
                    Section {
                        Label("Notifications are off. Turn them on in Settings to get reminders.", systemImage: "bell.slash")
                            .font(.footnote)
                    }
                }
                let upcoming = appointments.filter { $0.isUpcoming && !($0.vehicle?.isRetired ?? true) }
                Section {
                    ForEach(upcoming) { a in
                        Button { editingAppointment = a } label: { AppointmentRow(appointment: a, showVehicle: vehicles.count > 1) }
                            .buttonStyle(.plain)
                    }
                    if !vehicles.isEmpty {
                        Button { booking = true } label: { Label("Book an Appointment", systemImage: "calendar.badge.plus") }
                    }
                } header: {
                    Text("Appointments")
                } footer: {
                    if upcoming.isEmpty && !vehicles.isEmpty { Text("Booked a shop or dealer visit? Add it here to see it on the dashboard and get a reminder.") }
                }
                let plans = vehicles.compactMap { v in FactoryCatalog.profile(for: v).map { (v, $0) } }
                if !plans.isEmpty {
                    Section("Factory Maintenance Plans") {
                        ForEach(plans, id: \.0.id) { v, p in FactoryPlanLink(vehicle: v, profile: p) }
                    }
                }
                let active = schedules.filter { !($0.vehicle?.isRetired ?? true) }
                ForEach([MaintenanceSchedule.Status.overdue, .dueSoon, .ok], id: \.self) { status in
                    let items = active.filter { $0.status == status }.sorted { ($0.nextDate ?? .distantFuture) < ($1.nextDate ?? .distantFuture) }
                    if !items.isEmpty {
                        Section(status == .overdue ? "Overdue Maintenance" : status == .dueSoon ? "Maintenance Due Soon" : "Upcoming Maintenance") {
                            ForEach(items) { s in
                                NavigationLink { ScheduleEditView(schedule: s, vehicle: s.vehicle!) } label: {
                                    ScheduleRow(schedule: s, showVehicle: true)
                                }
                            }
                        }
                    }
                }
                let expiring = documents.filter { $0.expiryDate != nil }.sorted { $0.expiryDate! < $1.expiryDate! }
                if !expiring.isEmpty {
                    Section("Document Expiry") {
                        ForEach(expiring) { d in
                            HStack {
                                Image(systemName: d.type.symbol).foregroundStyle(.tint).frame(width: 28)
                                VStack(alignment: .leading) {
                                    Text(d.title.isEmpty ? d.type.label : d.title)
                                    Text(d.vehicle?.displayName ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                let exp = d.expiryDate!
                                Text(exp < .now ? "Expired" : Fmt.date(exp))
                                    .font(.caption).foregroundStyle(exp < .now ? .red : .secondary)
                            }
                        }
                    }
                }
                if !vehicles.isEmpty {
                    Section {
                        ForEach(vehicles) { v in
                            NavigationLink { ScheduleEditView(schedule: nil, vehicle: v) } label: {
                                Label("New Schedule for \(v.displayName)", systemImage: "plus")
                            }
                        }
                    }
                }
            }
            .overlay {
                if schedules.isEmpty && documents.isEmpty && vehicles.isEmpty {
                    EmptyStateView(title: "No Reminders", message: vehicles.isEmpty ? "Add a vehicle first." : "Create maintenance schedules by date or mileage.", symbol: "bell")
                }
            }
            .navigationTitle("Service")
            .sheet(isPresented: $booking) { AppointmentEditView(appointment: nil) }
            .sheet(item: $editingAppointment) { AppointmentEditView(appointment: $0) }
            .task {
                notificationsAllowed = await NotificationManager.shared.requestAuthorization()
            }
        }
    }
}

struct ScheduleRow: View {
    let schedule: MaintenanceSchedule
    var showVehicle = false
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 4)
                Circle().trim(from: 0, to: schedule.progress)
                    .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: schedule.category.symbol).font(.caption).foregroundStyle(color)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(schedule.title).font(.subheadline.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if schedule.status != .ok {
                Text(schedule.status == .overdue ? "Overdue" : "Soon")
                    .font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(color.opacity(0.15), in: Capsule()).foregroundStyle(color)
            }
        }
    }
    private var color: Color {
        switch schedule.status {
        case .overdue: .red
        case .dueSoon: .orange
        case .ok: .green
        }
    }
    private var detail: String {
        var parts: [String] = []
        if showVehicle, let v = schedule.vehicle { parts.append(v.displayName) }
        if let d = schedule.nextDate { parts.append("by \(Fmt.date(d))") }
        if let o = schedule.nextOdometer, let v = schedule.vehicle {
            let left = o - v.odometer
            parts.append(left >= 0 ? "in \(Fmt.distance(left, v.distanceUnit))" : "\(Fmt.distance(-left, v.distanceUnit)) over")
        }
        return parts.joined(separator: " · ")
    }
}

struct ScheduleEditView: View {
    let schedule: MaintenanceSchedule?
    let vehicle: Vehicle
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var category: ServiceCategory = .oilChange
    @State private var byDate = true
    @State private var months = 6
    @State private var byDistance = true
    @State private var distance: Double? = 5000
    @State private var lastDate = Date.now
    @State private var lastOdo: Double?
    @State private var notify = true
    @State private var notes = ""
    @State private var loaded = false

    static let templates: [(String, ServiceCategory, Int, Double)] = [
        ("Oil Change", .oilChange, 6, 5000), ("Tire Rotation", .tires, 6, 6000),
        ("Brake Inspection", .brakes, 12, 12000), ("Engine Air Filter", .filters, 12, 15000),
        ("Cabin Air Filter", .filters, 12, 15000), ("Coolant Flush", .coolant, 60, 60000),
        ("Transmission Fluid", .transmissionFluid, 48, 50000), ("Spark Plugs", .sparkPlugs, 0, 60000),
        ("Front Differential Fluid", .frontDifferential, 48, 40000), ("Rear Differential Fluid", .rearDifferential, 48, 40000),
        ("Transfer Case Fluid", .transferCase, 72, 60000), ("U-Joint Greasing", .uJoints, 6, 5000),
        ("Wheel Alignment", .alignment, 24, 0), ("Battery Check", .battery, 12, 0),
        ("State Inspection", .inspection, 12, 0), ("Wiper Blades", .wipers, 12, 0),
    ]

    var body: some View {
        Form {
            if schedule == nil {
                Section("Templates") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(Self.templates, id: \.0) { t in
                                Button(t.0) {
                                    title = t.0; category = t.1; months = t.2; byDate = t.2 > 0
                                    distance = t.3 > 0 ? (vehicle.distanceUnit == .miles ? t.3 : (t.3 * 1.6).rounded()) : nil
                                    byDistance = t.3 > 0
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
            Section {
                TextField("Title", text: $title)
                Picker("Category", selection: $category) {
                    ForEach(ServiceCategory.choices(including: category)) { Text($0.label).tag($0) }
                }
            }
            Section("Repeat Every") {
                Toggle("By Time", isOn: $byDate)
                if byDate { Stepper("\(months) month\(months == 1 ? "" : "s")", value: $months, in: 1...120) }
                Toggle("By Distance", isOn: $byDistance)
                if byDistance {
                    TextField("Distance (\(vehicle.distanceUnit.abbr))", value: $distance, format: .number).keyboardType(.numberPad)
                }
            }
            Section("Last Done") {
                DatePicker("Date", selection: $lastDate, displayedComponents: .date)
                TextField("Odometer (\(vehicle.distanceUnit.abbr))", value: $lastOdo, format: .number).keyboardType(.numberPad)
            }
            Section {
                Toggle("Notify Me", isOn: $notify)
                TextField("Notes", text: $notes, axis: .vertical)
            } footer: {
                Text("Date reminders arrive a week before. Mileage reminders arrive when you log an odometer reading near the due mileage.")
            }
            if let s = schedule {
                Section {
                    Button("Mark Done Today at \(Fmt.distance(vehicle.odometer, vehicle.distanceUnit))") {
                        s.markDone(date: .now, odometer: vehicle.odometer)
                        NotificationManager.shared.rescheduleAll(context)
                        dismiss()
                    }
                    Button("Delete Schedule", role: .destructive) {
                        context.delete(s)
                        NotificationManager.shared.rescheduleAll(context)
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(schedule == nil ? "New Schedule" : "Edit Schedule")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { commitEditing(then: save) }.disabled(title.isEmpty || (!byDate && !byDistance))
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let s = schedule {
                title = s.title; category = s.category
                byDate = s.intervalMonths > 0; months = max(1, s.intervalMonths)
                byDistance = s.intervalDistance > 0; distance = s.intervalDistance > 0 ? s.intervalDistance : nil
                lastDate = s.lastDoneDate; lastOdo = s.lastDoneOdometer; notify = s.notifyEnabled; notes = s.notes
            } else {
                lastOdo = vehicle.odometer
            }
        }
    }

    private func save() {
        let s = schedule ?? MaintenanceSchedule()
        if schedule == nil { context.insert(s); s.vehicle = vehicle }
        s.title = title; s.category = category
        s.intervalMonths = byDate ? months : 0
        s.intervalDistance = byDistance ? (distance ?? 0) : 0
        if s.lastDoneDate != lastDate || s.lastDoneOdometer != (lastOdo ?? 0) {
            s.markDone(date: lastDate, odometer: lastOdo ?? 0)
        }
        s.notifyEnabled = notify; s.notes = notes
        Task {
            _ = await NotificationManager.shared.requestAuthorization()
            NotificationManager.shared.rescheduleAll(context)
            NotificationManager.shared.checkMileage(for: vehicle)
        }
        dismiss()
    }
}
