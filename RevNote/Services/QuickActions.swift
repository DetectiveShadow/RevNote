import SwiftUI
import SwiftData
import UIKit

/// The shortcuts shown when you touch and hold RevNote's icon on the Home Screen.
/// iOS shows at most four for an app.
enum QuickAction: String, CaseIterable, Identifiable {
    case service, fuel, carWash, receipt

    var id: String { rawValue }
    var type: String { "com.revnote.quick.\(rawValue)" }

    var title: String {
        switch self {
        case .service: "Add Service"
        case .fuel: "Add Fuel"
        case .carWash: "Log Car Wash"
        case .receipt: "Scan Receipt"
        }
    }
    var subtitle: String? {
        switch self {
        case .receipt: "Fills in the amount, date and shop"
        default: nil
        }
    }
    var symbol: String {
        switch self {
        case .service: "wrench.and.screwdriver"
        case .fuel: "fuelpump"
        case .carWash: "bubbles.and.sparkles"
        case .receipt: "doc.viewfinder"
        }
    }

    var shortcutItem: UIApplicationShortcutItem {
        UIApplicationShortcutItem(type: type, localizedTitle: title, localizedSubtitle: subtitle,
                                  icon: UIApplicationShortcutIcon(systemImageName: symbol))
    }

    init?(shortcut: UIApplicationShortcutItem) {
        guard let a = Self.allCases.first(where: { $0.type == shortcut.type }) else { return nil }
        self = a
    }

    /// Registers the Home Screen shortcuts. Called at launch.
    @MainActor static func install() {
        UIApplication.shared.shortcutItems = allCases.map(\.shortcutItem)
    }
}

/// Hands a chosen shortcut from UIKit to the SwiftUI views.
@MainActor @Observable
final class QuickActionRouter {
    static let shared = QuickActionRouter()
    var pending: QuickAction?

    init() {
        // For testing in the simulator: -quickAction carWash
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-quickAction"), i + 1 < args.count { pending = QuickAction(rawValue: args[i + 1]) }
    }
}

/// Receives shortcuts while the app is running or in the background.
final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        guard let action = QuickAction(shortcut: shortcutItem) else { completionHandler(false); return }
        MainActor.assumeIsolated { QuickActionRouter.shared.pending = action }
        completionHandler(true)
    }
}

/// The screen a shortcut opens.
struct QuickActionSheet: View {
    let action: QuickAction
    var body: some View {
        switch action {
        case .service: ServiceTypeGrid(vehicle: nil)
        case .fuel: FuelEditView(preselected: nil)
        case .carWash: ExpenseEditView(preselected: nil, initialCategory: .wash, initialTitle: "Car Wash")
        case .receipt: ReceiptKindPicker()
        }
    }
}

/// "Scan Receipt": choose what the receipt is for, then the camera or scanner opens
/// and on-device text recognition fills in the amount, date and shop.
struct ReceiptKindPicker: View {
    enum Kind: String, Identifiable, CaseIterable {
        case service, fuel, registration, wash, detailing, cleaning, accessories, other
        var id: String { rawValue }
        var label: String {
            switch self {
            case .service: "Service or Repair"
            case .fuel: "Fuel"
            case .registration: "Registration & Taxes"
            case .wash: "Car Wash"
            case .detailing: "Detailing"
            case .cleaning: "Cleaning Supplies"
            case .accessories: "Accessories & Parts"
            case .other: "Other Expense"
            }
        }
        var symbol: String {
            switch self {
            case .service: "wrench.and.screwdriver.fill"
            case .fuel: "fuelpump.fill"
            case .registration: ExpenseCategory.registration.symbol
            case .wash: ExpenseCategory.wash.symbol
            case .detailing: ExpenseCategory.detailing.symbol
            case .cleaning: ExpenseCategory.cleaning.symbol
            case .accessories: ExpenseCategory.accessories.symbol
            case .other: ExpenseCategory.other.symbol
            }
        }
        var color: Color {
            switch self {
            case .service: Theme.accent
            case .fuel: .orange
            case .registration: ExpenseCategory.registration.color
            case .wash: ExpenseCategory.wash.color
            case .detailing: ExpenseCategory.detailing.color
            case .cleaning: ExpenseCategory.cleaning.color
            case .accessories: ExpenseCategory.accessories.color
            case .other: ExpenseCategory.other.color
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Kind?

    var body: some View {
        switch chosen {
        case .service: ServiceEditView(autoCapture: true)
        case .fuel: FuelEditView(autoCapture: true)
        case .registration: ExpenseEditView(initialCategory: .registration, initialTitle: "Registration renewal", autoCapture: true)
        case .wash: ExpenseEditView(initialCategory: .wash, autoCapture: true)
        case .detailing: ExpenseEditView(initialCategory: .detailing, autoCapture: true)
        case .cleaning: ExpenseEditView(initialCategory: .cleaning, autoCapture: true)
        case .accessories: ExpenseEditView(initialCategory: .accessories, autoCapture: true)
        case .other: ExpenseEditView(initialCategory: .other, autoCapture: true)
        case nil:
            NavigationStack {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Kind.allCases) { k in
                            Button { chosen = k } label: {
                                VStack(spacing: 12) {
                                    Image(systemName: k.symbol)
                                        .font(.system(size: 26, weight: .semibold))
                                        .foregroundStyle(k.color)
                                        .frame(width: 58, height: 58)
                                        .background(k.color.opacity(0.15), in: Circle())
                                    Text(k.label).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity, minHeight: 120)
                                .rnCard(padding: 12, radius: 20)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                    Text("Next, scan or photograph the receipt. RevNote reads the amount, date and shop for you.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                }
                .background(Theme.bg)
                .navigationTitle("What's the Receipt For?")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
        }
    }
}

enum DefaultPresets {
    /// Adds quick-add expense presets once, so "Car wash" and friends are one tap away.
    /// Existing presets with the same name are left alone, and deleted ones don't come back.
    @MainActor static func installIfNeeded(_ context: ModelContext) {
        // Detailing became its own category: move an older "Detailing" preset over.
        for p in (try? context.fetch(FetchDescriptor<ExpensePreset>())) ?? []
        where p.name.lowercased() == "detailing" && p.category == .wash { p.categoryRaw = ExpenseCategory.detailing.rawValue }
        let key = "defaultPresetsInstalled.v2"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let existing = Set(((try? context.fetch(FetchDescriptor<ExpensePreset>())) ?? []).map { $0.name.lowercased() })
        let defaults: [(String, ExpenseCategory)] = [
            ("Car Wash", .wash), ("Detailing", .detailing), ("Cleaning Supplies", .cleaning),
            ("Accessory", .accessories), ("Registration", .registration), ("Parking", .parking), ("Tolls", .tolls)
        ]
        for (name, category) in defaults where !existing.contains(name.lowercased()) {
            context.insert(ExpensePreset(name: name, category: category))
        }
        UserDefaults.standard.set(true, forKey: key)
    }
}
