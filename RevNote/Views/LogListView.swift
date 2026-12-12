import SwiftUI
import SwiftData

struct LogListView: View {
    var fixedVehicle: Vehicle?
    @Query(sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @Environment(\.modelContext) private var context
    @State private var kindFilter: EntryKind?
    @State private var vehicleFilter: UUID?
    @State private var search = ""
    @State private var editing: LogEntry?

    /// Pushed inside another NavigationStack (e.g. from Reports).
    var embedded = false

    init(fixedVehicle: Vehicle? = nil, initialKind: EntryKind? = nil, embedded: Bool = false) {
        self.fixedVehicle = fixedVehicle
        self.embedded = embedded
        _kindFilter = State(initialValue: initialKind)
    }

    private var entries: [LogEntry] {
        let scope: [Vehicle]
        if let v = fixedVehicle { scope = [v] }
        else if let id = vehicleFilter { scope = vehicles.filter { $0.id == id } }
        else { scope = vehicles }
        return scope.flatMap { $0.entries() }
            .filter { kindFilter == nil || $0.kind == kindFilter }
            .filter { search.isEmpty || "\($0.title) \($0.vendor) \($0.notes) \($0.category)".localizedCaseInsensitiveContains(search) }
            .sorted { $0.date > $1.date }
    }

    private var grouped: [(month: Date, items: [LogEntry])] {
        Dictionary(grouping: entries, by: { $0.date.startOfMonth })
            .map { ($0.key, $0.value) }
            .sorted { $0.month > $1.month }
    }

    var body: some View {
        let content = List {
            Section {
                Picker("Type", selection: $kindFilter) {
                    Text("All").tag(EntryKind?.none)
                    ForEach(EntryKind.allCases) { Text($0.label).tag(EntryKind?.some($0)) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            ForEach(grouped, id: \.month) { group in
                Section {
                    ForEach(group.items) { e in
                        Button { editing = e } label: { EntryRow(entry: e, showVehicle: fixedVehicle == nil && vehicleFilter == nil) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button(role: .destructive) { delete(e) } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                } header: {
                    HStack {
                        Text(group.month.formatted(.dateTime.month(.wide).year()))
                        Spacer()
                        Text(Fmt.money(group.items.reduce(0) { $0 + $1.amount }, group.items.first?.currency ?? "USD"))
                    }
                }
            }
        }
        .overlay {
            if entries.isEmpty {
                EmptyStateView(title: "Nothing Here Yet", message: "Log services, fill-ups and expenses with the + button.", symbol: "list.bullet.rectangle")
            }
        }
        .searchable(text: $search, prompt: "Search notes, vendors, categories")
        .navigationTitle(fixedVehicle?.displayName ?? "History")
        .toolbar {
            if fixedVehicle == nil && vehicles.count > 1 {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Vehicle", selection: $vehicleFilter) {
                            Text("All Vehicles").tag(UUID?.none)
                            ForEach(vehicles) { Text($0.displayName).tag(UUID?.some($0.id)) }
                        }
                    } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if !vehicles.isEmpty { AddEntryMenu(vehicle: fixedVehicle ?? vehicles.first { $0.id == vehicleFilter }) }
            }
        }
        .sheet(item: $editing) { EntryEditSheet(entry: $0) }

        if fixedVehicle == nil && !embedded { NavigationStack { content } } else { content }
    }

    private func delete(_ e: LogEntry) {
        if let m = context.model(for: e.id) as? ServiceRecord {
            for u in m.partUsages ?? [] { u.part?.quantity += u.quantity }
            context.delete(m)
        } else if let m = context.model(for: e.id) as? FuelLog { context.delete(m) }
        else if let m = context.model(for: e.id) as? Expense { context.delete(m) }
    }
}
