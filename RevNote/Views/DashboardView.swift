import SwiftUI
import SwiftData
import Charts

struct MonthKindTotal: Identifiable {
    var id: String { "\(month.timeIntervalSince1970)-\(kind.rawValue)" }
    let month: Date
    let kind: EntryKind
    let amount: Double
}

struct CategoryTotal: Identifiable {
    var id: String { name }
    let name: String
    let amount: Double
}

struct MonthTotal: Identifiable {
    var id: Date { month }
    let month: Date
    let amount: Double
}

enum ChartData {
    static func monthly(_ entries: [LogEntry], months: Int = 12, ending: Date = .now) -> [MonthKindTotal] {
        let cal = Calendar.current
        let start = cal.date(byAdding: .month, value: -(months - 1), to: ending.startOfMonth)!
        var out: [MonthKindTotal] = []
        for i in 0..<months {
            let m = cal.date(byAdding: .month, value: i, to: start)!
            for k in EntryKind.allCases {
                let sum = entries.filter { $0.kind == k && $0.date.startOfMonth == m }.reduce(0) { $0 + $1.amount }
                out.append(MonthKindTotal(month: m, kind: k, amount: sum))
            }
        }
        return out
    }
    /// One total per month from `start` through the month of `end`.
    static func monthTotals(_ entries: [LogEntry], from start: Date, to end: Date = .now) -> [MonthTotal] {
        let cal = Calendar.current
        var out: [MonthTotal] = []
        var m = start.startOfMonth
        while m <= end {
            let sum = entries.filter { $0.date.startOfMonth == m }.reduce(0) { $0 + $1.amount }
            out.append(MonthTotal(month: m, amount: sum))
            m = cal.date(byAdding: .month, value: 1, to: m)!
        }
        return out
    }
    static func byCategory(_ entries: [LogEntry]) -> [CategoryTotal] {
        Dictionary(grouping: entries, by: \.category)
            .map { CategoryTotal(name: $0.key, amount: $0.value.reduce(0) { $0 + $1.amount }) }
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
    }
}

struct DashboardView: View {
    @Query(filter: #Predicate<Vehicle> { !$0.isRetired }, sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @Query private var schedules: [MaintenanceSchedule]
    @Query(sort: \Appointment.date) private var appointments: [Appointment]
    @State private var selectedVehicleID: UUID?
    @State private var booking = false
    @State private var editingAppointment: Appointment?
    @State private var didPickDefault = false
    @State private var showSettings = false
    @State private var editing: LogEntry?

    private var scope: [Vehicle] {
        guard let id = selectedVehicleID else { return vehicles }
        return vehicles.filter { $0.id == id }
    }
    private var currency: String { scope.first?.currencyCode ?? "USD" }
    private var entries: [LogEntry] { scope.flatMap { $0.entries() } }
    private var cal: Calendar { Calendar.current }
    private var yearStart: Date { cal.date(from: cal.dateComponents([.year], from: .now))! }
    private var year: Int { cal.component(.year, from: .now) }

    var body: some View {
        NavigationStack {
            ScrollView {
                if vehicles.isEmpty {
                    EmptyStateView(title: "Welcome to RevNote",
                                   message: "Add your first vehicle in the Garage tab to start tracking service, fuel and spending.",
                                   symbol: "car.side")
                        .padding(.top, 80)
                } else {
                    VStack(spacing: 14) {
                        vehicleFilter
                        InstrumentCluster(vehicles: scope, schedules: dueItems(all: true), appointment: upcomingAppointments.first)
                        appointmentsCard
                        spendingCard
                        kindGrid
                        recentCard
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
            }
            .background(Theme.bg)
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { RevNoteWordmark(size: 24).fixedSize() }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if !vehicles.isEmpty { AddEntryMenu(vehicle: scope.count == 1 ? scope.first : nil) }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(item: $editing) { EntryEditSheet(entry: $0) }
            .sheet(isPresented: $booking) { AppointmentEditView(appointment: nil, preselected: scope.count == 1 ? scope.first : nil) }
            .sheet(item: $editingAppointment) { AppointmentEditView(appointment: $0) }
            .onAppear {
                if !didPickDefault { selectedVehicleID = vehicles.first?.id; didPickDefault = true }
            }
        }
    }

    private var vehicleFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(vehicles) { v in
                    FilterChip(title: v.displayName, selected: selectedVehicleID == v.id) { selectedVehicleID = v.id }
                }
                if vehicles.count > 1 {
                    FilterChip(title: "All Vehicles", selected: selectedVehicleID == nil) { selectedVehicleID = nil }
                }
            }
        }
    }

    // MARK: Spending

    private var spendingCard: some View {
        let ytd = entries.filter { $0.date >= yearStart }
        let total = ytd.reduce(0) { $0 + $1.amount }
        let lastYearStart = cal.date(byAdding: .year, value: -1, to: yearStart)!
        let sameDayLastYear = cal.date(byAdding: .year, value: -1, to: .now)!
        let lastYear = entries.filter { $0.date >= lastYearStart && $0.date <= sameDayLastYear }.reduce(0) { $0 + $1.amount }
        let months = ChartData.monthTotals(ytd, from: yearStart)
        let byKind = EntryKind.allCases.map { k in (value: ytd.filter { $0.kind == k }.reduce(0) { $0 + $1.amount }, color: k.color) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(text: "Spent in \(String(year))", symbol: "dollarsign.circle")
                    MoneyText(amount: total, currency: currency, size: 38)
                }
                Spacer()
                ChangeBadge(current: total, previous: lastYear, label: "vs \(String(year - 1))")
            }
            Chart(months) { m in
                AreaMark(x: .value("Month", m.month, unit: .month), y: .value("Amount", m.amount))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.45), Theme.accent.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Month", m.month, unit: .month), y: .value("Amount", m.amount))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.narrow)).foregroundStyle(.secondary)
                }
            }
            .frame(height: 120)
            ShareBar(parts: byKind)
                .padding(.top, 4)
        }
        .rnCard()
    }

    private var kindGrid: some View {
        let ytd = entries.filter { $0.date >= yearStart }
        let total = max(ytd.reduce(0) { $0 + $1.amount }, 0.01)
        let sixMonths = cal.date(byAdding: .month, value: -5, to: Date.now.startOfMonth)!
        let summaries = scope.map { VehicleSummary.make($0, from: yearStart) }
        let dist = summaries.reduce(0) { $0 + $1.distanceDriven }
        let unit = scope.first?.distanceUnit ?? .miles
        let fuelLogs = scope.flatMap(\.allFuel).filter { $0.date >= yearStart }
        let econ = scope.count == 1 && !fuelLogs.isEmpty ? FuelStats.compute(scope[0].allFuel, unit: unit).averageLabel : nil
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(EntryKind.allCases) { k in
                let items = ytd.filter { $0.kind == k }
                let sum = items.reduce(0) { $0 + $1.amount }
                let caption: String = switch k {
                case .fuel: "\(items.count) fill-ups" + (econ.map { " · \($0)" } ?? "")
                case .service: "\(items.count) services"
                case .expense: "\(items.count) expenses"
                }
                KindTile(title: k == .expense ? "Expenses" : k.label, color: k.color, share: sum / total,
                         amount: sum, currency: currency, caption: caption,
                         spark: ChartData.monthTotals(entries.filter { $0.kind == k && $0.date >= sixMonths }, from: sixMonths),
                         line: k == .fuel)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Circle().fill(Theme.accent).frame(width: 7, height: 7)
                    Text("Distance").font(.caption.weight(.semibold))
                }
                ValueUnit(value: Fmt.number(dist), unit: unit.abbr, size: 22)
                Spacer(minLength: 0)
                Text(dist > 0 ? "\(Fmt.money(total / dist, currency)) per \(unit.abbr)" : "Log odometer to see cost per \(unit.abbr)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(height: 104, alignment: .topLeading)
            .rnCard(padding: 14, radius: 18)
        }
    }

    // MARK: Due soon & recent

    private func dueItems(all: Bool = false) -> [MaintenanceSchedule] {
        let ids = Set(scope.map(\.id))
        return schedules.filter { s in
            guard let v = s.vehicle, ids.contains(v.id) else { return false }
            return all || s.status != .ok
        }.sorted { ($0.status, $0.lifeLeft) < ($1.status, $1.lifeLeft) }
    }

    private var upcomingAppointments: [Appointment] {
        let ids = Set(scope.map(\.id))
        return appointments.filter { a in a.isUpcoming && a.vehicle.map { ids.contains($0.id) } == true }
    }

    /// Booked shop visits, so the dashboard never just says "nothing scheduled" when something is.
    private var appointmentsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Caption(text: "Appointments", symbol: "calendar")
                Spacer()
                Button { booking = true } label: { Label("Book", systemImage: "plus") }
                    .font(.caption.weight(.semibold)).buttonStyle(.bordered).controlSize(.mini)
            }
            if upcomingAppointments.isEmpty {
                Text("No appointments booked. Tap Book when you schedule a shop or dealer visit.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(upcomingAppointments.prefix(3)) { a in
                Button { editingAppointment = a } label: { AppointmentRow(appointment: a, showVehicle: scope.count > 1) }
                    .buttonStyle(.plain)
            }
        }
        .rnCard()
    }

    private var warrantyAlerts: [(Vehicle, WarrantyStatus)] {
        scope.flatMap { v in
            (FactoryCatalog.profile(for: v)?.warranties ?? []).map { (v, WarrantyStatus(term: $0, vehicle: v)) }
                .filter { $0.1.isEndingSoon }
        }
    }

    private var recentCard: some View {
        Card(title: "Recent Activity", symbol: "clock") {
            let recent = entries.sorted { $0.date > $1.date }.prefix(5)
            if recent.isEmpty { Text("Nothing logged yet.").foregroundStyle(.secondary) }
            ForEach(Array(recent)) { e in
                Button { editing = e } label: { EntryRow(entry: e, showVehicle: scope.count > 1) }.buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Instrument cluster

/// The top of the dashboard, styled like a car's digital instrument cluster:
/// a spending gauge and an economy gauge either side of the car, a digital odometer,
/// warning lights for maintenance, and a trip-computer line with what's next.
struct InstrumentCluster: View {
    let vehicles: [Vehicle]
    let schedules: [MaintenanceSchedule]
    var appointment: Appointment?

    private var single: Vehicle? { vehicles.count == 1 ? vehicles[0] : nil }
    private var currency: String { vehicles.first?.currencyCode ?? "USD" }
    private var unit: DistanceUnit { vehicles.first?.distanceUnit ?? .miles }
    private var cal: Calendar { Calendar.current }
    private var yearStart: Date { cal.date(from: cal.dateComponents([.year], from: .now))! }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 4) {
                spendGauge
                center.frame(maxWidth: .infinity)
                rightGauge
            }
            if let v = single { idStrip(v) }
            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
            TelltaleStrip(lights: TelltaleStrip.lights(for: vehicles))
            tripComputer
        }
        .padding(16)
        .background {
            ZStack {
                Theme.cluster
                RadialGradient(colors: [Theme.accent.opacity(0.22), .clear], center: .top, startRadius: 0, endRadius: 260)
                LinearGradient(colors: [.white.opacity(0.04), .clear], startPoint: .top, endPoint: .center)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.08)))
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
        .environment(\.colorScheme, .dark)
    }

    // Left: this month's spending against the 12-month average.
    private var spendGauge: some View {
        let entries = vehicles.flatMap { $0.entries() }
        let thisMonth = entries.filter { $0.date >= Date.now.startOfMonth }.reduce(0) { $0 + $1.amount }
        let yearAgo = cal.date(byAdding: .month, value: -12, to: Date.now.startOfMonth)!
        let avg = entries.filter { $0.date >= yearAgo && $0.date < Date.now.startOfMonth }.reduce(0) { $0 + $1.amount } / 12
        let scale = max(avg * 2, thisMonth * 1.1, 1)
        let tint: Color = avg > 0 && thisMonth > avg * 1.25 ? Theme.warn : Theme.accent
        return ClusterGauge(fraction: thisMonth / scale, value: compactMoney(thisMonth),
                            unit: avg > 0 ? "avg \(compactMoney(avg))" : "this month", title: "Spend / mo", tint: tint)
            .frame(width: 112)
    }

    // Right: fuel economy for one vehicle, otherwise cost per distance.
    @ViewBuilder private var rightGauge: some View {
        if let v = single, !v.allFuel.isEmpty, let avg = FuelStats.compute(v.allFuel, unit: v.distanceUnit).average {
            let stats = FuelStats.compute(v.allFuel, unit: v.distanceUnit)
            let best = stats.points.map(\.distancePerUnit).max() ?? avg
            let latest = stats.points.last?.distancePerUnit ?? avg
            let electric = stats.isElectric
            let (value, unitLabel): (String, String) = {
                if electric { return (Fmt.number(avg, digits: 1), "\(v.distanceUnit.abbr)/kWh") }
                if v.distanceUnit == .miles { return (Fmt.number(avg, digits: 1), "MPG") }
                return (Fmt.number(100 / avg, digits: 1), "L/100km")
            }()
            ClusterGauge(fraction: latest / max(best * 1.15, 1), value: value, unit: unitLabel,
                         title: "Economy", tint: Theme.gauge2)
                .frame(width: 112)
        } else {
            let summaries = vehicles.map { VehicleSummary.make($0, from: yearStart) }
            let dist = summaries.reduce(0) { $0 + $1.distanceDriven }
            let spent = summaries.reduce(0) { $0 + $1.totalCost }
            let cpd = dist > 0 ? spent / dist : 0
            ClusterGauge(fraction: cpd / 1.0, value: dist > 0 ? Fmt.money(cpd, currency) : "—",
                         unit: "per \(unit.abbr)", title: "Cost", tint: Theme.gauge2)
                .frame(width: 112)
        }
    }

    /// Plate, VIN and registration, like the info line on a car's display.
    @ViewBuilder private func idStrip(_ v: Vehicle) -> some View {
        let reg = v.registrationExpiry
        let soon = Calendar.current.date(byAdding: .day, value: 30, to: .now) ?? .now
        let regColor: Color = reg.map { $0 < .now ? Theme.alert : $0 < soon ? Theme.warn : .white } ?? .white.opacity(0.4)
        HStack(spacing: 0) {
            idCell("PLATE", v.plate.isEmpty ? "—" : v.plate.uppercased())
            idDivider
            idCell("VIN", v.vin.isEmpty ? "—" : (v.vin.count > 8 ? "…" + String(v.vin.suffix(8)) : v.vin).uppercased())
            idDivider
            idCell("REG", reg.map { $0.formatted(.dateTime.month(.abbreviated).year()).uppercased() } ?? "—", color: regColor)
        }
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
    private var idDivider: some View { Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1, height: 24) }
    private func idCell(_ label: String, _ value: String, color: Color = .white) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.system(size: 8.5, weight: .bold)).tracking(1.2).foregroundStyle(Theme.accent)
            Text(value).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var center: some View {
        VStack(spacing: 6) {
            if let v = single {
                Group {
                    if let d = v.photoData, let img = UIImage(data: d) {
                        Image(uiImage: img).resizable().scaledToFill()
                    } else {
                        Image(systemName: v.kind.symbol).font(.system(size: 34)).foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.accent.opacity(0.2))
                    }
                }
                .frame(width: 96, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.12)))
                .shadow(color: Theme.accent.opacity(0.35), radius: 10)
                Text(v.displayName).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                odometer(v.odometer)
            } else {
                Image(systemName: "car.2.fill").font(.system(size: 30)).foregroundStyle(.white.opacity(0.85))
                    .frame(height: 62)
                Text("\(vehicles.count) vehicles").font(.caption.weight(.semibold)).foregroundStyle(.white)
            }
            let driven = vehicles.map { VehicleSummary.make($0, from: yearStart).distanceDriven }.reduce(0, +)
            Text("TRIP \(String(cal.component(.year, from: .now)))  \(Fmt.number(driven)) \(unit.abbr)")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    /// Six-digit odometer readout, like a real cluster.
    private func odometer(_ value: Double) -> some View {
        let digits = String(format: "%06d", Int(value.rounded()) % 1_000_000)
        return HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(digits)
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .tracking(1)
            Text(unit.abbr.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
        }
        .accessibilityLabel("Odometer \(Fmt.distance(value, unit))")
    }

    private var tripComputer: some View {
        VStack(spacing: 6) {
            if let a = appointment { appointmentLine(a) }
            let items = attentionItems
            if items.isEmpty {
                allGoodLine
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.prefix(6).enumerated()), id: \.element.id) { i, item in
                        if i > 0 { Rectangle().fill(.white.opacity(0.06)).frame(height: 1).padding(.leading, 29) }
                        attentionRow(item)
                    }
                    if items.count > 6 {
                        Text("+\(items.count - 6) more in the Service tab")
                            .font(.caption2).foregroundStyle(.white.opacity(0.5)).padding(.vertical, 6)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 3)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    /// Something yellow (due soon) or red (overdue / expired). Green items aren't listed.
    struct AttentionItem: Identifiable {
        let id: String
        let overdue: Bool
        let symbol: String
        let title: String
        let detail: String
        var color: Color { overdue ? Theme.alert : Theme.warn }
    }

    private var attentionItems: [AttentionItem] {
        let showVehicle = vehicles.count > 1
        func name(_ v: Vehicle?) -> String { showVehicle ? (v?.displayName ?? "") + " · " : "" }
        var items: [AttentionItem] = schedules.filter { $0.status != .ok }.map { s in
            AttentionItem(id: "s-\(s.id)", overdue: s.status == .overdue, symbol: s.category.symbol,
                          title: s.title.isEmpty ? s.category.label : s.title,
                          detail: name(s.vehicle) + s.remainingText)
        }
        let soon = cal.date(byAdding: .day, value: 30, to: .now) ?? .now
        func expiry(_ d: Date) -> String { d < .now ? "expired \(Fmt.date(d))" : "expires \(Fmt.date(d))" }
        for v in vehicles {
            for doc in v.allDocuments where doc.type != .registration {
                guard let d = doc.expiryDate, d < soon else { continue }
                items.append(AttentionItem(id: "d-\(doc.id)", overdue: d < .now, symbol: "doc.text.fill",
                                           title: doc.title.isEmpty ? doc.type.label : doc.title,
                                           detail: name(v) + expiry(d)))
            }
            if let d = v.registrationExpiry, d < soon {
                items.append(AttentionItem(id: "r-\(v.id)", overdue: d < .now, symbol: "doc.text.fill",
                                           title: "Registration", detail: name(v) + expiry(d)))
            }
            for term in FactoryCatalog.profile(for: v)?.warranties ?? [] {
                let w = WarrantyStatus(term: term, vehicle: v)
                if w.isEndingSoon {
                    items.append(AttentionItem(id: "w-\(v.id)-\(term.id)", overdue: false, symbol: "checkmark.shield.fill",
                                               title: "\(term.name) Warranty Ending", detail: name(v) + w.remainingText))
                }
            }
        }
        // Red first, then yellow; schedules arrive already sorted by how close they are.
        return items.enumerated().sorted { a, b in
            a.element.overdue != b.element.overdue ? a.element.overdue : a.offset < b.offset
        }.map(\.element)
    }

    private func attentionRow(_ item: AttentionItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.symbol).font(.caption.weight(.semibold)).foregroundStyle(item.color)
                .shadow(color: item.color.opacity(0.8), radius: 4).frame(width: 19)
            Text(item.title).font(.footnote.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
            Spacer(minLength: 4)
            Text(item.detail).font(.caption.monospacedDigit()).foregroundStyle(item.color)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title), \(item.overdue ? "overdue" : "due soon"), \(item.detail)")
    }

    private func appointmentLine(_ a: Appointment) -> some View {
        HStack(spacing: 10) {
            Text("APPT").font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundStyle(.white.opacity(0.45))
            Image(systemName: "calendar").font(.caption).foregroundStyle(Theme.accent)
            Text(a.displayTitle).font(.footnote.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
            Spacer(minLength: 4)
            Text(a.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                .font(.caption.monospacedDigit()).foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Everything's green: say so, and show what's coming up next.
    private var allGoodLine: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(Theme.ok)
                .shadow(color: Theme.ok.opacity(0.7), radius: 4)
            if let s = schedules.first {
                Text("All Good").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                Spacer(minLength: 4)
                Text("Next: \(s.title.isEmpty ? s.category.label : s.title) · \(s.remainingText)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.6)).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                Text("No maintenance scheduled").font(.footnote).foregroundStyle(.white.opacity(0.6))
                Spacer()
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func compactMoney(_ v: Double) -> String {
        v.formatted(.currency(code: currency).precision(.fractionLength(0)))
    }
}

// MARK: - Building blocks

struct KindTile: View {
    let title: String
    let color: Color
    let share: Double
    let amount: Double
    let currency: String
    let caption: String
    let spark: [MonthTotal]
    var line = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.caption.weight(.semibold))
                Spacer()
                Text("\(Int((share * 100).rounded()))%").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            MoneyText(amount: amount, currency: currency, size: 22)
            Chart(spark) { m in
                if line {
                    LineMark(x: .value("M", m.month), y: .value("A", m.amount))
                        .interpolationMethod(.catmullRom).foregroundStyle(color)
                } else {
                    BarMark(x: .value("M", m.month, unit: .month), y: .value("A", m.amount))
                        .foregroundStyle(color.opacity(0.8)).cornerRadius(2)
                        .clipShape(Capsule())
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .frame(height: 22)
            Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(height: 104, alignment: .topLeading)
        .rnCard(padding: 14, radius: 18)
    }
}

/// A schedule with its "life left" bar.
struct ScheduleLifeRow: View {
    let schedule: MaintenanceSchedule
    var showVehicle = false
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: schedule.category.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(schedule.category.color)
                .frame(width: 34, height: 34)
                .background(schedule.category.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(schedule.title.isEmpty ? schedule.category.label : schedule.title).font(.subheadline.weight(.semibold))
                    if showVehicle, let v = schedule.vehicle {
                        Text(v.displayName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if schedule.status != .ok {
                        Text(schedule.status == .overdue ? "Overdue" : "Soon")
                            .font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 2)
                            .background(schedule.statusColor.opacity(0.15), in: Capsule())
                            .foregroundStyle(schedule.statusColor)
                    }
                }
                LifeBar(remaining: schedule.lifeLeft, tint: schedule.statusColor)
                Text(schedule.remainingText).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.medium))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(selected ? Theme.accent : Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(selected ? .clear : Theme.stroke))
                .foregroundStyle(selected ? Color.black : .primary)
        }
        .buttonStyle(.plain)
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Caption(text: title, symbol: symbol)
            Text(value).font(.system(.title3, design: .rounded).bold()).minimumScaleFactor(0.6).lineLimit(1)
        }
        .rnCard(padding: 14, radius: 16)
    }
}

struct Card<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol).font(.headline)
            content
        }
        .rnCard()
    }
}

struct EntryRow: View {
    let entry: LogEntry
    var showVehicle = false
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(entry.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(entry.tint)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Fmt.money(entry.amount, entry.currency)).font(.subheadline.weight(.semibold).monospacedDigit())
                }
                if entry.kind == .fuel, let log = context.model(for: entry.id) as? FuelLog {
                    fuelChips(log)
                } else {
                    HStack(spacing: 4) {
                        Text([Fmt.date(entry.date), showVehicle ? entry.vehicleName : nil, entry.vendor.isEmpty ? nil : entry.vendor]
                            .compactMap { $0 }.joined(separator: " · "))
                            .lineLimit(1)
                        if entry.attachmentCount > 0 {
                            Spacer(minLength: 4)
                            Image(systemName: "paperclip")
                            Text("\(entry.attachmentCount)")
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Odometer, volume and price chips, with an arrow showing whether the price per unit went up or down.
    private func fuelChips(_ log: FuelLog) -> some View {
        let unit = log.fuelType.volumeUnit(for: log.vehicle?.distanceUnit ?? .miles)
        let previous = log.vehicle?.allFuel.filter { $0.date < log.date }.max { $0.date < $1.date }
        let delta = previous.map { log.pricePerUnit - $0.pricePerUnit } ?? 0
        return HStack(spacing: 5) {
            Text(entry.date.formatted(.dateTime.month(.abbreviated).day())).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            if log.odometer > 0 { Chip(text: Fmt.distance(log.odometer, log.vehicle?.distanceUnit ?? .miles), tint: Theme.fuel) }
            Chip(text: "\(Fmt.number(log.volume, digits: 1)) \(unit)")
            if log.grade != .none { Chip(text: log.grade.short, tint: Theme.fuel) }
            if log.pricePerUnit > 0 {
                Chip(text: log.pricePerUnit.formatted(.currency(code: entry.currency).precision(.fractionLength(2...3))),
                     symbol: abs(delta) < 0.005 ? nil : (delta > 0 ? "arrow.up" : "arrow.down"),
                     tint: abs(delta) < 0.005 ? .secondary : (delta > 0 ? Theme.alert : Theme.ok))
            }
        }
        .lineLimit(1)
    }
}
