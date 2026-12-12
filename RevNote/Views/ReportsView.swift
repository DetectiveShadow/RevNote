import SwiftUI
import SwiftData
import Charts
import PDFKit

enum ReportRange: String, CaseIterable, Identifiable {
    case thisMonth, last3, thisYear, last12, lastYear, all, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .thisMonth: "This month"
        case .last3: "Last 3 months"
        case .thisYear: "This year"
        case .last12: "Last 12 months"
        case .lastYear: "Last year"
        case .all: "All time"
        case .custom: "Custom"
        }
    }
    func dates(custom: (Date, Date)) -> (Date, Date) {
        let cal = Calendar.current
        let now = Date.now
        let yearStart = cal.date(from: cal.dateComponents([.year], from: now))!
        switch self {
        case .thisMonth: return (now.startOfMonth, now)
        case .last3: return (cal.date(byAdding: .month, value: -3, to: now)!, now)
        case .thisYear: return (yearStart, now)
        case .last12: return (cal.date(byAdding: .month, value: -12, to: now)!, now)
        case .lastYear: return (cal.date(byAdding: .year, value: -1, to: yearStart)!, yearStart.addingTimeInterval(-1))
        case .all: return (Date(timeIntervalSince1970: 0), now)
        case .custom: return custom
        }
    }
}

struct QuickReport: Identifiable {
    let id = UUID()
    let config: ReportConfig
}

struct ReportsView: View {
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @State private var selectedIDs: Set<UUID> = []
    @State private var range: ReportRange = .thisYear
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -6, to: .now)!
    @State private var customEnd = Date.now
    @State private var includeServices = true
    @State private var includeFuel = true
    @State private var includeExpenses = true
    @State private var showExport = false
    @State private var quickVehicleID: UUID?
    @State private var quickYear = Calendar.current.component(.year, from: .now)
    @State private var quickReport: QuickReport?

    private var years: [Int] {
        let cal = Calendar.current
        let now = cal.component(.year, from: .now)
        let first = vehicles.flatMap { $0.entries() }.map { cal.component(.year, from: $0.date) }.min() ?? now
        return Array((min(first, now)...now).reversed())
    }
    /// One vehicle, or every vehicle with activity that year (retired ones included).
    private var quickVehicles: [Vehicle] {
        if let id = quickVehicleID { return vehicles.filter { $0.id == id } }
        let (s, e) = ReportConfig.yearBounds(quickYear)
        let active = vehicles.filter { !$0.entries(from: s, to: e).isEmpty }
        return active.isEmpty ? vehicles.filter { !$0.isRetired } : active
    }

    private var selected: [Vehicle] {
        selectedIDs.isEmpty ? vehicles.filter { !$0.isRetired } : vehicles.filter { selectedIDs.contains($0.id) }
    }
    private var config: ReportConfig {
        let (s, e) = range.dates(custom: (customStart, customEnd))
        return ReportConfig(vehicles: selected, start: s, end: e, includeServices: includeServices,
                            includeFuel: includeFuel, includeExpenses: includeExpenses)
    }
    private var currency: String { selected.first?.currencyCode ?? "USD" }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Vehicle", selection: $quickVehicleID) {
                        Text("All Vehicles").tag(UUID?.none)
                        ForEach(vehicles) { v in Text(v.displayName).tag(Optional(v.id)) }
                    }
                    Picker("Year", selection: $quickYear) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                    Button {
                        quickReport = QuickReport(config: .spending(quickVehicles, year: quickYear))
                    } label: {
                        Label("Spending Report", systemImage: "dollarsign.circle")
                    }
                    Button {
                        quickReport = QuickReport(config: .maintenance(quickVehicles, year: quickYear))
                    } label: {
                        Label("Service & Maintenance Report", systemImage: "wrench.and.screwdriver")
                    }
                } header: {
                    Text("PDF Reports")
                } footer: {
                    Text("Pick a vehicle and a year, then create a PDF you can preview, print or share.")
                }
                .disabled(vehicles.isEmpty)

                Section("Custom Report") {
                    NavigationLink {
                        VehicleMultiPicker(vehicles: vehicles, selection: $selectedIDs)
                    } label: {
                        LabeledContent("Vehicles", value: selectedIDs.isEmpty ? "All active" : selected.map(\.displayName).joined(separator: ", "))
                    }
                    Picker("Period", selection: $range) { ForEach(ReportRange.allCases) { Text($0.label).tag($0) } }
                    if range == .custom {
                        DatePicker("From", selection: $customStart, displayedComponents: .date)
                        DatePicker("To", selection: $customEnd, in: customStart..., displayedComponents: .date)
                    }
                    Toggle("Services", isOn: $includeServices)
                    Toggle("Fuel", isOn: $includeFuel)
                    Toggle("Expenses", isOn: $includeExpenses)
                }

                let entries = config.allEntries
                let total = entries.reduce(0) { $0 + $1.amount }
                Section("Summary") {
                    VStack(alignment: .leading, spacing: 8) {
                        Caption(text: "Total for This Period", symbol: "dollarsign.circle")
                        MoneyText(amount: total, currency: currency, size: 36)
                        ShareBar(parts: EntryKind.allCases.map { k in
                            (value: entries.filter { $0.kind == k }.reduce(0) { $0 + $1.amount }, color: k.color)
                        })
                    }
                    .padding(.vertical, 4)
                    LabeledContent("Entries", value: "\(entries.count)")
                    ForEach(EntryKind.allCases) { k in
                        let sum = entries.filter { $0.kind == k }.reduce(0) { $0 + $1.amount }
                        if sum > 0 {
                            LabeledContent {
                                Text(Fmt.money(sum, currency)).monospacedDigit()
                            } label: {
                                HStack(spacing: 8) { Circle().fill(k.color).frame(width: 8, height: 8); Text(k.label) }
                            }
                        }
                    }
                    let dist = selected.reduce(0) { $0 + VehicleSummary.make($1, from: config.startOfDay, to: config.endOfDay).distanceDriven }
                    if dist > 0 {
                        LabeledContent("Distance", value: Fmt.distance(dist, selected.first?.distanceUnit ?? .miles))
                        LabeledContent("Cost per \(selected.first?.distanceUnit.abbr ?? "mi")", value: Fmt.money(total / dist, currency))
                    }
                }

                if !entries.isEmpty {
                    Section("Monthly Totals") {
                        let months = max(1, min(24, Calendar.current.dateComponents([.month], from: config.startOfDay, to: config.endOfDay).month! + 1))
                        Chart(ChartData.monthly(entries, months: months, ending: config.endOfDay)) { m in
                            BarMark(x: .value("Month", m.month, unit: .month), y: .value("Amount", m.amount))
                                .foregroundStyle(by: .value("Type", m.kind.label))
                        }
                        .chartForegroundStyleScale(["Service": Theme.service, "Fuel": Theme.fuel, "Expense": Theme.expense])
                        .frame(height: 180)
                    }
                    Section("By Category") {
                        let cats = ChartData.byCategory(entries)
                        let top = max(cats.map(\.amount).max() ?? 1, 0.01)
                        ForEach(cats) { c in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(c.name).font(.subheadline)
                                    Spacer()
                                    Text(Fmt.money(c.amount, currency)).font(.subheadline.monospacedDigit())
                                }
                                GeometryReader { geo in
                                    Capsule().fill(categoryColor(named: c.name))
                                        .frame(width: max(4, geo.size.width * c.amount / top))
                                }
                                .frame(height: 6)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if selected.count > 1 {
                    Section("Vehicle Comparison") {
                        ComparisonTable(vehicles: selected, start: config.startOfDay, end: config.endOfDay, kinds: config.kinds)
                    }
                }

                Section {
                    Button { showExport = true } label: {
                        Label("Export, Print or Share…", systemImage: "square.and.arrow.up")
                    }
                    .disabled(selected.isEmpty)
                }
            }
            .navigationTitle("Reports")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { LogListView(embedded: true) } label: {
                        Label("History", systemImage: "list.bullet.rectangle")
                    }
                }
            }
            .sheet(isPresented: $showExport) { NavigationStack { ReportExportView(config: config) } }
            .sheet(item: $quickReport) { q in NavigationStack { ReportExportView(config: q.config) } }
        }
    }
}

struct VehicleMultiPicker: View {
    let vehicles: [Vehicle]
    @Binding var selection: Set<UUID>
    var body: some View {
        List {
            Button { selection = [] } label: {
                HStack { Text("All active vehicles"); Spacer(); if selection.isEmpty { Image(systemName: "checkmark") } }
            }
            ForEach(vehicles) { v in
                Button {
                    if selection.contains(v.id) { selection.remove(v.id) } else { selection.insert(v.id) }
                } label: {
                    HStack {
                        Text(v.displayName + (v.isRetired ? " (retired)" : ""))
                        Spacer()
                        if selection.contains(v.id) { Image(systemName: "checkmark") }
                    }
                }
            }
        }
        .navigationTitle("Vehicles")
    }
}

struct ComparisonTable: View {
    let vehicles: [Vehicle]
    let start: Date
    let end: Date
    let kinds: Set<EntryKind>
    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 8) {
            GridRow {
                Text("").gridColumnAlignment(.leading)
                Text("Total").bold()
                Text("Per dist.").bold()
                Text("Economy").bold()
            }
            .font(.caption)
            Divider()
            ForEach(vehicles) { v in
                let s = VehicleSummary.make(v, from: start, to: end)
                let total = v.entries(from: start, to: end).filter { kinds.contains($0.kind) }.reduce(0) { $0 + $1.amount }
                let fuel = FuelStats.compute(v.allFuel.filter { $0.date >= start && $0.date <= end }, unit: v.distanceUnit)
                GridRow {
                    Text(v.displayName).lineLimit(1).gridColumnAlignment(.leading)
                    Text(Fmt.money(total, v.currencyCode))
                    Text(s.distanceDriven > 0 ? "\(Fmt.money(total / s.distanceDriven, v.currencyCode))/\(v.distanceUnit.abbr)" : "—")
                    Text(fuel.average == nil ? "—" : fuel.averageLabel)
                }
                .font(.caption.monospacedDigit())
            }
        }
    }
}

struct ReportExportView: View {
    @State var config: ReportConfig
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var pdfURL: URL?
    @State private var csvURL: URL?
    @State private var pdfData: Data?

    var body: some View {
        Form {
            Section("Report") {
                TextField("Title", text: $config.title)
                if config.kind != .maintenance {
                    Toggle("Services", isOn: $config.includeServices)
                    Toggle("Fuel", isOn: $config.includeFuel)
                    Toggle("Expenses", isOn: $config.includeExpenses)
                }
                Toggle("Show Prices", isOn: $config.showPrices)
                Toggle("Include Receipt Images", isOn: $config.includeReceiptThumbnails)
            }
            Section {
                Button { generate() } label: { Label(pdfData == nil ? "Generate" : "Update PDF", systemImage: "doc.badge.gearshape") }
            } footer: {
                Text("Hide prices to share a clean service history with a buyer or mechanic.")
            }
            if let pdfURL, let pdfData {
                Section("PDF") {
                    PDFPreview(data: pdfData).frame(height: 360)
                    ShareLink(item: pdfURL) { Label("Share or Save PDF", systemImage: "square.and.arrow.up") }
                    Button { ReportGenerator.print(pdf: pdfData, jobName: config.title) } label: {
                        Label("Print", systemImage: "printer")
                    }
                }
            }
            if let csvURL {
                Section("Spreadsheet") {
                    ShareLink(item: csvURL) { Label("Share or Save CSV", systemImage: "tablecells") }
                }
            }
        }
        .navigationTitle("Export")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        .onAppear { if pdfData == nil { generate() } }
    }

    private func generate() {
        let data = ReportGenerator.pdf(config, context: context)
        pdfData = data
        pdfURL = ReportGenerator.writeTemp(data, name: ReportGenerator.fileName(config, ext: "pdf"))
        let csv = ReportGenerator.csv(config)
        csvURL = ReportGenerator.writeTemp(Data(csv.utf8), name: ReportGenerator.fileName(config, ext: "csv"))
    }
}

struct PDFPreview: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) {
        v.document = PDFDocument(data: data)
    }
}
