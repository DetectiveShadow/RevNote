import SwiftUI
import SwiftData

enum AppTab: String { case dashboard, garage, service, docs, reports, log }

struct ContentView: View {
    @State private var tab: AppTab = {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tab"), i + 1 < args.count, let t = AppTab(rawValue: args[i + 1]) { return t == .log ? .reports : t }
        return .dashboard
    }()

    var body: some View {
        TabView(selection: $tab) {
            DashboardView()
                .tabItem { Label("Dashboard", systemImage: "gauge.with.dots.needle.67percent") }
                .tag(AppTab.dashboard)
            GarageView()
                .tabItem { Label("Garage", systemImage: "car.2.fill") }
                .tag(AppTab.garage)
            RemindersView()
                .tabItem { Label("Service", systemImage: "wrench.and.screwdriver.fill") }
                .tag(AppTab.service)
            DocsView()
                .tabItem { Label("Docs", systemImage: "folder.fill") }
                .tag(AppTab.docs)
            ReportsView()
                .tabItem { Label("Reports", systemImage: "chart.bar.doc.horizontal") }
                .tag(AppTab.reports)
        }
    }
}

/// Menu to add a service, fuel or expense entry.
struct AddEntryMenu: View {
    var vehicle: Vehicle?
    @State private var adding: EntryKind?
    var body: some View {
        Menu {
            ForEach(EntryKind.allCases) { k in
                Button { adding = k } label: { Label("Add \(k.label)", systemImage: k.symbol) }
            }
        } label: {
            Image(systemName: "plus.circle.fill").font(.title3)
        }
        .accessibilityLabel("Add entry")
        .sheet(item: $adding) { kind in
            EntryEditor(kind: kind, vehicle: vehicle)
        }
    }
}

/// Opens the right editor for a kind, new or existing.
struct EntryEditor: View {
    let kind: EntryKind
    var vehicle: Vehicle?
    var body: some View {
        switch kind {
        case .service: ServiceTypeGrid(vehicle: vehicle)
        case .fuel: FuelEditView(preselected: vehicle)
        case .expense: ExpenseEditView(preselected: vehicle)
        }
    }
}

struct EmptyStateView: View {
    let title: String
    let message: String
    let symbol: String
    var body: some View {
        ContentUnavailableView(title, systemImage: symbol, description: Text(message))
    }
}

struct VehiclePhoto: View {
    let vehicle: Vehicle
    var size: CGFloat = 48
    var body: some View {
        Group {
            if let d = vehicle.photoData, let img = UIImage(data: d) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Theme.accent.opacity(0.85), Theme.accent.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: vehicle.kind.symbol).font(.system(size: size * 0.42)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
    }
}

struct VehiclePicker: View {
    @Query(filter: #Predicate<Vehicle> { !$0.isRetired }, sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @Binding var selection: Vehicle?
    var body: some View {
        Picker("Vehicle", selection: $selection) {
            if selection == nil { Text("Choose…").tag(Vehicle?.none) }
            ForEach(vehicles) { v in Text(v.displayName).tag(Vehicle?.some(v)) }
        }
        .onAppear { if selection == nil { selection = vehicles.first } }
    }
}

extension View {
    func decimalField() -> some View { keyboardType(.decimalPad) }
}


/// First step of logging a service: a grid of big, colorful service-type tiles.
/// Tapping one opens the service form already set to that type.
struct ServiceTypeGrid: View {
    var vehicle: Vehicle?
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: ServiceCategory?
    @State private var chosenExpense: ExpenseCategory?
    @State private var search = ""
    /// Car care that isn't maintenance. Shown here because people look for it under services,
    /// but saved as expenses so the Service & maintenance report stays a maintenance record.
    private var careTiles: [ExpenseCategory] {
        [.wash, .detailing].filter { search.isEmpty || $0.label.localizedCaseInsensitiveContains(search) }
    }

    private var categories: [ServiceCategory] {
        ServiceCategory.choices().filter { search.isEmpty || $0.label.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        if let chosen {
            ServiceEditView(preselected: vehicle, initialCategory: chosen)
        } else if let chosenExpense {
            ExpenseEditView(preselected: vehicle, initialCategory: chosenExpense, initialTitle: chosenExpense.label)
        } else {
            NavigationStack {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(categories) { c in
                            Button { chosen = c } label: {
                                VStack(spacing: 12) {
                                    Image(systemName: c.symbol)
                                        .font(.system(size: 26, weight: .semibold))
                                        .foregroundStyle(c.color)
                                        .frame(width: 58, height: 58)
                                        .background(c.color.opacity(0.15), in: Circle())
                                        .shadow(color: c.color.opacity(0.35), radius: 10)
                                    Text(c.label).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity, minHeight: 120)
                                .rnCard(padding: 12, radius: 20)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                    if !careTiles.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Car Care").font(.headline)
                            Text("Saved with your expenses, so they count toward spending but stay out of the maintenance report.")
                                .font(.footnote).foregroundStyle(.secondary)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                ForEach(careTiles) { c in
                                    Button { chosenExpense = c } label: {
                                        VStack(spacing: 12) {
                                            Image(systemName: c.symbol)
                                                .font(.system(size: 26, weight: .semibold))
                                                .foregroundStyle(c.color)
                                                .frame(width: 58, height: 58)
                                                .background(c.color.opacity(0.15), in: Circle())
                                                .shadow(color: c.color.opacity(0.35), radius: 10)
                                            Text(c.label).font(.subheadline.weight(.semibold))
                                        }
                                        .frame(maxWidth: .infinity, minHeight: 120)
                                        .rnCard(padding: 12, radius: 20)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding([.horizontal, .bottom])
                    }
                }
                .background(Theme.bg)
                .searchable(text: $search, prompt: "Search service types")
                .navigationTitle("Add Service")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
        }
    }
}
