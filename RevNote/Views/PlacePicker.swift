import SwiftUI
import SwiftData
import MapKit
import CoreLocation

/// What kind of place an entry happened at. Decides what "Nearby" looks for and which recent places come first.
enum PlaceKind {
    case fuel, charging, carWash, parts, service, any

    var title: String {
        switch self {
        case .fuel: "Gas Station"
        case .charging: "Charging Station"
        case .carWash: "Car Wash"
        case .parts: "Parts Store"
        case .service: "Shop"
        case .any: "Place"
        }
    }
    /// What Apple Maps is asked for when listing places around you.
    var nearbyQuery: String {
        switch self {
        case .fuel: "gas station"
        case .charging: "EV charging station"
        case .carWash: "car wash"
        case .parts: "auto parts store"
        case .service: "auto repair"
        case .any: "automotive"
        }
    }
    var symbol: String {
        switch self {
        case .fuel: "fuelpump.fill"
        case .charging: "bolt.car.fill"
        case .carWash: "drop.fill"
        case .parts: "shippingbox.fill"
        case .service: "wrench.and.screwdriver.fill"
        case .any: "mappin"
        }
    }

    static func forExpense(_ c: ExpenseCategory) -> PlaceKind {
        switch c {
        case .wash, .detailing: .carWash
        case .accessories, .cleaning: .parts
        default: .any
        }
    }
}

/// A place picked from Apple Maps or from your history.
struct PickedPlace: Identifiable, Hashable {
    var name: String
    var address: String
    var latitude: Double = 0
    var longitude: Double = 0
    var distance: CLLocationDistance?
    var phone: String = ""
    var id: String { (name + "|" + address).lowercased() }

    init(name: String, address: String, latitude: Double = 0, longitude: Double = 0, distance: CLLocationDistance? = nil) {
        self.name = name; self.address = address; self.latitude = latitude; self.longitude = longitude; self.distance = distance
    }

    init(_ item: MKMapItem, from here: CLLocation?) {
        let p = item.placemark
        let street = [p.subThoroughfare, p.thoroughfare].compactMap { $0 }.joined(separator: " ")
        let cityLine = [p.locality, [p.administrativeArea, p.postalCode].compactMap { $0 }.joined(separator: " ")]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        let address = [street, cityLine].filter { !$0.isEmpty }.joined(separator: ", ")
        let c = p.coordinate
        self.init(name: item.name ?? street, address: address.isEmpty ? (p.title ?? "") : address,
                  latitude: c.latitude, longitude: c.longitude,
                  distance: here.map { CLLocation(latitude: c.latitude, longitude: c.longitude).distance(from: $0) })
        phone = item.phoneNumber ?? ""
    }
}

/// Asks for location only while the picker is open ("While Using the App"); never tracks in the background.
@Observable
final class PlaceLocator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var status: CLAuthorizationStatus
    var location: CLLocation?
    var failed = false

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func start() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        status = m.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways { m.requestLocation() }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        location = locations.last
    }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) { failed = true }
}

/// Pick where a fill-up, wash, purchase or service happened: places near you, a search, or places you've used before.
struct PlacePickerView: View {
    let kind: PlaceKind
    var initialQuery = ""
    let onPick: (PickedPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var locator = PlaceLocator()
    @State private var query = ""
    @State private var nearby: [PickedPlace] = []
    @State private var results: [PickedPlace] = []
    @State private var recent: [PickedPlace] = []
    @State private var loadingNearby = false
    @State private var searching = false

    private var locationAllowed: Bool { locator.status == .authorizedWhenInUse || locator.status == .authorizedAlways }

    var body: some View {
        NavigationStack {
            List {
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section("Search Results") {
                        if searching && results.isEmpty { ProgressView().frame(maxWidth: .infinity) }
                        else if results.isEmpty { Text("No matches. Try the business name and city.").foregroundStyle(.secondary) }
                        ForEach(results) { row($0, symbol: "mappin.circle.fill") }
                    }
                } else {
                    if !recent.isEmpty {
                        Section("Recent") { ForEach(recent) { row($0, symbol: "clock.arrow.circlepath") } }
                    }
                    Section {
                        if locationAllowed {
                            if loadingNearby && nearby.isEmpty { ProgressView().frame(maxWidth: .infinity) }
                            else if nearby.isEmpty {
                                Text(locator.failed ? "Couldn't get your location. Search by name instead." : "Nothing found nearby. Search by name instead.")
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(nearby) { row($0) }
                        } else if locator.status == .denied || locator.status == .restricted {
                            Text("Location is off for RevNote, so it can't list places near you. You can still search by name.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Turn On in Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                        } else {
                            Button { locator.start() } label: { Label("Show Places Near Me", systemImage: "location.fill") }
                        }
                    } header: {
                        Text("Nearby")
                    } footer: {
                        Text("Location is used only while this list is open, to find \(kind.nearbyQuery)s around you. Only the place you pick is saved.")
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search name or address")
            .navigationTitle("Choose \(kind.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear {
                recent = RecentPlaces.list(kind: kind, in: context)
                if locator.status != .notDetermined { locator.start() }
            }
            .task(id: locator.location?.coordinate.latitude) { await loadNearby() }
            .task(id: query) { await search() }
        }
    }

    private func row(_ p: PickedPlace, symbol: String? = nil) -> some View {
        Button {
            onPick(p)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol ?? kind.symbol).foregroundStyle(Theme.accent).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).foregroundStyle(.primary)
                    if !p.address.isEmpty { Text(p.address).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if let d = p.distance {
                    Text(Measurement(value: d, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road)))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func loadNearby() async {
        guard let here = locator.location else { return }
        loadingNearby = true
        defer { loadingNearby = false }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = kind.nearbyQuery
        req.resultTypes = .pointOfInterest
        req.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 10_000, longitudinalMeters: 10_000)
        let items = (try? await MKLocalSearch(request: req).start())?.mapItems ?? []
        nearby = Self.unique(items.map { PickedPlace($0, from: here) })
            .sorted { ($0.distance ?? .infinity) < ($1.distance ?? .infinity) }
            .prefix(15).map { $0 }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { results = []; return }
        try? await Task.sleep(for: .milliseconds(350))   // wait for typing to pause
        guard !Task.isCancelled else { return }
        searching = true
        defer { searching = false }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = text
        req.resultTypes = [.pointOfInterest, .address]
        if let here = locator.location {
            req.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
        }
        let items = (try? await MKLocalSearch(request: req).start())?.mapItems ?? []
        guard !Task.isCancelled else { return }
        results = Self.unique(items.map { PickedPlace($0, from: locator.location) }).prefix(20).map { $0 }
    }

    private static func unique(_ list: [PickedPlace]) -> [PickedPlace] {
        var seen = Set<String>()
        return list.filter { seen.insert($0.id).inserted }
    }
}

/// Places from your own entries, newest first, so your usual station or shop is one tap.
enum RecentPlaces {
    static func list(kind: PlaceKind, in context: ModelContext) -> [PickedPlace] {
        var dated: [(Date, PickedPlace)] = []
        func add(_ date: Date, _ name: String, _ address: String, _ lat: Double, _ lon: Double) {
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty, n != "DIY" else { return }
            dated.append((date, PickedPlace(name: n, address: address, latitude: lat, longitude: lon)))
        }
        switch kind {
        case .fuel, .charging:
            for f in (try? context.fetch(FetchDescriptor<FuelLog>())) ?? [] where (f.fuelType == .electric) == (kind == .charging) {
                add(f.date, f.station, f.stationAddress, f.latitude, f.longitude)
            }
        case .service:
            for s in (try? context.fetch(FetchDescriptor<ServiceRecord>())) ?? [] where !s.isDIY {
                add(s.date, s.vendor.isEmpty ? s.shopName : s.vendor, s.shopAddress, s.latitude, s.longitude)
            }
        case .carWash, .parts, .any:
            for e in (try? context.fetch(FetchDescriptor<Expense>())) ?? [] where kind == .any || PlaceKind.forExpense(e.category) == kind {
                add(e.date, e.vendor, e.vendorAddress, e.latitude, e.longitude)
            }
            if kind == .parts {
                // Stores used for DIY jobs count as parts stores too.
                for s in (try? context.fetch(FetchDescriptor<ServiceRecord>())) ?? [] where s.isDIY {
                    add(s.date, s.vendor.isEmpty ? s.shopName : s.vendor, s.shopAddress, s.latitude, s.longitude)
                }
            }
        }
        var seen = Set<String>()
        return dated.sorted { $0.0 > $1.0 }.map(\.1).filter { seen.insert($0.name.lowercased()).inserted }.prefix(6).map { $0 }
    }
}

/// Name + address fields with a button that opens the place picker.
struct PlaceFields: View {
    let kind: PlaceKind
    let namePrompt: String
    @Binding var name: String
    @Binding var address: String
    @Binding var latitude: Double
    @Binding var longitude: Double
    @State private var picking = false

    var body: some View {
        Button { picking = true } label: {
            Label(name.isEmpty ? "Find \(kind.title)" : "Choose a Different \(kind.title)", systemImage: "mappin.and.ellipse")
        }
        TextField(namePrompt, text: $name)
        TextField("Address", text: $address, axis: .vertical)
            .onChange(of: address) { _, new in if new.isEmpty { latitude = 0; longitude = 0 } }
        .sheet(isPresented: $picking) {
            PlacePickerView(kind: kind, initialQuery: name) { p in
                name = p.name; address = p.address; latitude = p.latitude; longitude = p.longitude
            }
        }
    }
}
