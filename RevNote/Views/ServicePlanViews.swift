import SwiftUI
import SwiftData

// MARK: - Appointments

struct AppointmentRow: View {
    let appointment: Appointment
    var showVehicle = true

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(appointment.date.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.accent)
                Text(appointment.date.formatted(.dateTime.day()))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
            }
            .frame(width: 44, height: 46)
            .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: appointment.category.symbol).font(.caption).foregroundStyle(appointment.category.color)
                    Text(appointment.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if appointment.isCompleted {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.ok)
            } else if appointment.notify {
                Image(systemName: "bell.fill").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var detail: String {
        var parts = [appointment.date.formatted(.dateTime.weekday(.abbreviated).hour().minute())]
        if !appointment.shop.isEmpty { parts.append(appointment.shop) }
        if showVehicle, let v = appointment.vehicle { parts.append(v.displayName) }
        return parts.joined(separator: " · ")
    }
}

struct AppointmentEditView: View {
    let appointment: Appointment?
    var preselected: Vehicle?
    var presetTitle: String = ""
    var presetCategory: ServiceCategory?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Vehicle> { !$0.isRetired }, sort: \Vehicle.createdAt) private var vehicles: [Vehicle]

    @State private var vehicle: Vehicle?
    @State private var date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0,
                                                    of: Calendar.current.date(byAdding: .day, value: 1, to: .now)!)!
    @State private var category: ServiceCategory = .oilChange
    @State private var title = ""
    @State private var shop = ""
    @State private var address = ""
    @State private var phone = ""
    @State private var notes = ""
    @State private var notify = true
    @State private var lead = 60
    @State private var loaded = false
    @State private var loggingService = false
    @State private var pickingShop = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Vehicle", selection: $vehicle) {
                        Text("Choose").tag(Vehicle?.none)
                        ForEach(vehicles) { Text($0.displayName).tag(Vehicle?.some($0)) }
                    }
                    DatePicker("When", selection: $date)
                    Picker("Service", selection: $category) {
                        ForEach(ServiceCategory.choices(including: category)) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                    TextField("What's being done (e.g. 20K service)", text: $title)
                }
                Section("Shop") {
                    Button { pickingShop = true } label: {
                        Label(shop.isEmpty ? "Find Shop or Dealer" : "Choose a Different Shop", systemImage: "mappin.and.ellipse")
                    }
                    .sheet(isPresented: $pickingShop) {
                        PlacePickerView(kind: .service, initialQuery: shop) { p in
                            shop = p.name; address = p.address
                            if !p.phone.isEmpty { phone = p.phone }
                        }
                    }
                    TextField("Shop or dealer", text: $shop)
                    TextField("Address", text: $address)
                    TextField("Phone", text: $phone).keyboardType(.phonePad)
                }
                Section {
                    Toggle("Remind Me", isOn: $notify)
                    if notify {
                        Picker("Also Remind", selection: $lead) {
                            Text("30 minutes before").tag(30)
                            Text("1 hour before").tag(60)
                            Text("2 hours before").tag(120)
                            Text("Morning of (7 AM)").tag(-1)
                        }
                    }
                } footer: {
                    Text("You'll get a notification the day before at 6 PM, plus the one you choose here.")
                }
                Section("Notes") { TextField("Quote, things to ask about, etc.", text: $notes, axis: .vertical) }
                if let a = appointment {
                    Section {
                        if !a.isCompleted {
                            Button {
                                apply(to: a)   // keep any edits made on this screen
                                a.isCompleted = true
                                NotificationManager.shared.rescheduleAll(context)
                                loggingService = true
                            } label: { Label("Done: Log This Service", systemImage: "checkmark.circle") }
                        }
                        if !phone.isEmpty, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                            Link(destination: url) { Label("Call \(shop.isEmpty ? "shop" : shop)", systemImage: "phone") }
                        }
                        if !address.isEmpty,
                           let url = URL(string: "maps://?q=\(address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
                            Link(destination: url) { Label("Directions", systemImage: "map") }
                        }
                        Button("Delete Appointment", role: .destructive) {
                            context.delete(a)
                            NotificationManager.shared.rescheduleAll(context)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(appointment == nil ? "Book Appointment" : "Appointment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { commitEditing(then: save) }.disabled(vehicle == nil) }
            }
            .onAppear(perform: load)
            .sheet(isPresented: $loggingService, onDismiss: { dismiss() }) {
                ServiceEditView(preselected: vehicle, initialCategory: category,
                                initialTitle: title, initialVendor: shop, initialAddress: address, initialDate: date)
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let a = appointment {
            vehicle = a.vehicle; date = a.date; category = a.category; title = a.title; shop = a.shop
            address = a.address; phone = a.phone; notes = a.notes; notify = a.notify; lead = a.remindMinutesBefore
        } else {
            vehicle = preselected ?? (vehicles.count == 1 ? vehicles.first : nil)
            if let presetCategory { category = presetCategory }
            title = presetTitle
            // Reuse the last shop used for this vehicle.
            if let last = vehicle?.allAppointments.max(by: { $0.createdAt < $1.createdAt }) {
                shop = last.shop; address = last.address; phone = last.phone
            }
        }
    }

    private func apply(to a: Appointment) {
        a.vehicle = vehicle; a.date = date; a.category = category; a.title = title; a.shop = shop
        a.address = address; a.phone = phone; a.notes = notes; a.notify = notify; a.remindMinutesBefore = lead
    }

    private func save() {
        let a = appointment ?? Appointment()
        if appointment == nil { context.insert(a) }
        apply(to: a)
        Task {
            _ = await NotificationManager.shared.requestAuthorization()
            NotificationManager.shared.rescheduleAll(context)
        }
        dismiss()
    }
}

// MARK: - Factory plan & warranty

struct FactoryPlanView: View {
    @Bindable var vehicle: Vehicle
    let profile: FactoryProfile
    @Environment(\.modelContext) private var context
    @State private var addedMessage: String?
    @State private var booking: PlanItem?

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(profile.name).font(.title3.bold())
                    Text(profile.summary).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                Toggle(isOn: $vehicle.severeService) {
                    VStack(alignment: .leading) {
                        Text("Severe use")
                        Text("Off-road, towing, dusty roads or lots of short trips").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button {
                    let n = FactoryPlanner.apply(profile, to: vehicle, context: context)
                    addedMessage = n == 0 ? "Your reminders already cover this plan." : "Added \(n) reminder\(n == 1 ? "" : "s") from the factory plan."
                    Task {
                        _ = await NotificationManager.shared.requestAuthorization()
                        NotificationManager.shared.rescheduleAll(context)
                    }
                } label: {
                    Label("Add Plan to My Reminders", systemImage: "bell.badge")
                }
                if let addedMessage { Text(addedMessage).font(.footnote).foregroundStyle(Theme.ok) }
            }

            Section {
                if vehicle.warrantyStart == nil {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("In-service date")
                            Text("Not set: warranty is tracked by mileage only").font(.caption).foregroundStyle(Theme.warn)
                        }
                        Spacer()
                        Button("Set") { vehicle.inServiceDate = Calendar.current.startOfDay(for: .now) }
                            .buttonStyle(.bordered)
                    }
                } else {
                    DatePicker("In-service date", selection: Binding(
                        get: { vehicle.warrantyStart ?? .now }, set: { vehicle.inServiceDate = $0 }), displayedComponents: .date)
                }
                ForEach(vehicle.warrantyTerms) { w in WarrantyRow(status: WarrantyStatus(term: w, vehicle: vehicle)) }
                ExtendedWarrantyButton(vehicle: vehicle)
            } header: {
                Text("Warranty")
            } footer: {
                Text("Coverage starts on the in-service date (the day the vehicle was first sold or put into use) and ends at the time or mileage limit, whichever comes first. RevNote reminds you before each one ends.")
            }

            let next = nextMilestone
            Section("Mileage Plan") {
                ForEach(profile.milestones(severe: vehicle.severeService), id: \.miles) { m in
                    MilestoneRow(miles: m.miles, items: m.items, odometer: vehicle.odometer, isNext: m.miles == next) {
                        booking = m.items.first?.item
                    }
                }
            }

            Section("Every Item") {
                ForEach(profile.items(severe: vehicle.severeService)) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Image(systemName: item.category.symbol).foregroundStyle(item.category.color).frame(width: 22)
                            Text(item.title).font(.subheadline.weight(.semibold))
                            if item.severeOnly { Chip(text: "Severe", tint: Theme.warn) }
                        }
                        Text(item.intervalText.prefix(1).uppercased() + item.intervalText.dropFirst())
                            .font(.caption).foregroundStyle(Theme.accent)
                        if !item.detail.isEmpty { Text(item.detail).font(.caption).foregroundStyle(.secondary) }
                    }
                    .padding(.vertical, 2)
                }
            }

            if !profile.tips.isEmpty {
                Section("Good Habits") {
                    ForEach(profile.tips, id: \.self) { Text($0).font(.footnote) }
                }
            }
            Section {
                ForEach(profile.sources, id: \.url) { s in
                    if let url = URL(string: s.url) { Link(s.title, destination: url).font(.footnote) }
                }
            } header: {
                Text("Source")
            } footer: {
                Text("Summarized from the manufacturer's official documents. Your owner's manual and the vehicle's maintenance indicator have the final say.")
            }
        }
        .navigationTitle("Factory Plan")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: vehicle.inServiceDate) {
            FactoryPlanner.realignDates(profile, for: vehicle)
            NotificationManager.shared.rescheduleAll(context)
        }
        .sheet(item: $booking) { item in
            AppointmentEditView(appointment: nil, preselected: vehicle,
                                presetTitle: "\(Fmt.number(nextMilestone ?? 0))-mile service", presetCategory: item.category)
        }
    }

    private var nextMilestone: Double? {
        profile.milestones(severe: vehicle.severeService).first { $0.miles > vehicle.odometer }?.miles
    }
}

struct WarrantyRow: View {
    let status: WarrantyStatus
    var showName = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: status.isExpired ? "shield.slash" : "checkmark.shield.fill").foregroundStyle(color)
                Text(status.term.name).font(.subheadline.weight(.semibold))
                Spacer()
                Text(status.term.label).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            LifeBar(remaining: 1 - status.used, tint: color)
            HStack {
                Text(status.remainingText).font(.caption).foregroundStyle(status.isExpired || status.isEndingSoon ? color : .secondary)
                Spacer()
                if let d = status.term.deductible { Text(d).font(.caption.weight(.medium)).foregroundStyle(.secondary) }
            }
            Text(status.term.covers + (status.term.note.isEmpty ? "" : " " + status.term.note))
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }
    private var color: Color { status.isExpired ? Theme.alert : status.isEndingSoon ? Theme.warn : Theme.ok }
}

struct MilestoneRow: View {
    let miles: Double
    let items: [(item: PlanItem, at: Double)]
    let odometer: Double
    let isNext: Bool
    var onBook: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 2) {
                Text(Fmt.number(miles / 1000) + "K")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(isNext ? Theme.accent : passed ? .secondary : .primary)
                Text("mi").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: 52)
            VStack(alignment: .leading, spacing: 3) {
                if isNext {
                    Text("NEXT · in \(Fmt.number(miles - odometer)) mi").font(.caption2.weight(.heavy)).foregroundStyle(Theme.accent)
                }
                ForEach(items, id: \.item.id) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: entry.item.category.symbol)
                            .font(.caption).foregroundStyle(passed ? Color.secondary : entry.item.category.color)
                            .frame(width: 18)
                        Text(entry.item.title + (entry.at != miles ? " (at \(Fmt.number(entry.at / 1000))K)" : ""))
                            .font(.footnote)
                            .foregroundStyle(passed ? .secondary : .primary)
                        if entry.item.severeOnly { Chip(text: "Severe", tint: Theme.warn) }
                    }
                }
                if isNext {
                    Button("Book This Service", action: onBook).font(.footnote.weight(.semibold)).padding(.top, 2)
                        .buttonStyle(.borderless)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .listRowBackground(isNext ? Theme.accent.opacity(0.10) : nil)
    }
    private var passed: Bool { miles <= odometer }
}

/// Turns a factory plan into the vehicle's own reminders.
enum FactoryPlanner {
    /// Creates reminders for plan items the vehicle doesn't already have. Returns how many were added.
    @discardableResult
    static func apply(_ p: FactoryProfile, to v: Vehicle, context: ModelContext) -> Int {
        v.factoryProfileID = p.id
        let existing = Set(v.allSchedules.map { $0.title.lowercased() })
        var added = 0
        let cal = Calendar.current
        for item in p.items(severe: v.severeService) where !existing.contains(item.title.lowercased()) {
            let s = MaintenanceSchedule(title: item.title, category: item.category)
            s.intervalDistance = item.everyMiles
            s.intervalMonths = item.everyMonths
            s.notes = item.detail.isEmpty ? "From the factory plan." : "From the factory plan. \(item.detail)"

            // Start from the last logged service of this kind if there is one.
            if let last = v.allServices.filter({ $0.category == item.category }).max(by: { $0.date < $1.date }),
               item.category != .other, item.category != .fluids, item.category != .filters {
                s.lastDoneDate = last.date
                s.lastDoneOdometer = last.odometer
            } else {
                // Otherwise line up with the factory schedule: next due mileage at or after today's odometer.
                if item.everyMiles > 0 {
                    var due = item.startMiles
                    while due < v.odometer { due += item.everyMiles }
                    s.lastDoneOdometer = due - item.everyMiles
                } else {
                    s.lastDoneOdometer = v.odometer
                }
                s.lastDoneDate = alignedLastDone(item, v, cal: cal)
            }
            context.insert(s)
            s.vehicle = v
            added += 1
        }
        return added
    }

    /// For a time-based item, the "last done" date that puts the next due date on the factory
    /// calendar (counted from the in-service date). Without an in-service date, today.
    static func alignedLastDone(_ item: PlanItem, _ v: Vehicle, cal: Calendar = .current) -> Date {
        guard item.everyMonths > 0, let start = v.warrantyStart,
              var due = cal.date(byAdding: .month, value: item.startMonths > 0 ? item.startMonths : item.everyMonths, to: start)
        else { return .now }
        while due < .now, let next = cal.date(byAdding: .month, value: item.everyMonths, to: due) { due = next }
        return cal.date(byAdding: .month, value: -item.everyMonths, to: due) ?? .now
    }

    /// After the in-service date is set or changed: moves the dates of factory-plan reminders that
    /// haven't been done yet onto the factory calendar. Reminders you've already marked done are left alone.
    static func realignDates(_ p: FactoryProfile, for v: Vehicle) {
        let items = Dictionary(p.items(severe: v.severeService).map { ($0.title.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        for s in v.allSchedules where s.notes.hasPrefix("From the factory plan") {
            guard let item = items[s.title.lowercased()], item.everyMonths > 0 else { continue }
            let logged = v.allServices.contains { $0.category == item.category && $0.date >= s.lastDoneDate.addingTimeInterval(-86_400) }
            if !logged { s.lastDoneDate = alignedLastDone(item, v) }
        }
    }
}

/// Compact factory-plan entry point for the vehicle screen and Service tab.
struct FactoryPlanLink: View {
    let vehicle: Vehicle
    let profile: FactoryProfile

    var body: some View {
        NavigationLink {
            FactoryPlanView(vehicle: vehicle, profile: profile)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "list.clipboard.fill")
                    .font(.title3).foregroundStyle(Theme.accent)
                    .frame(width: 40, height: 40)
                    .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Factory Plan & Warranty").font(.subheadline.weight(.semibold))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }

    private var subtitle: String {
        let next = profile.milestones(severe: vehicle.severeService).first { $0.miles > vehicle.odometer }
        var parts = [vehicle.displayName]
        if let n = next { parts.append("next at \(Fmt.number(n.miles)) mi") }
        let soon = vehicle.warrantyTerms.map { WarrantyStatus(term: $0, vehicle: vehicle) }.filter(\.isEndingSoon)
        if let w = soon.first { parts.append("\(w.term.name) ending soon") }
        return parts.joined(separator: " · ")
    }
}
