import SwiftUI
import SwiftData
import UserNotifications

@main
struct RevNoteApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    let container: ModelContainer
    @State private var lock = AppLock()

    init() {
        container = Self.makeContainer()
        let args = ProcessInfo.processInfo.arguments
        let context = container.mainContext
        if args.contains("-resetData") { SampleData.deleteAll(context) }
        if args.contains("-seedMyVehicles") {
            let count = (try? context.fetchCount(FetchDescriptor<Vehicle>())) ?? 0
            if count == 0 { SampleData.addOwnerVehicles(into: context) }
        }
        if args.contains("-seedSampleData") {
            let count = (try? context.fetchCount(FetchDescriptor<Vehicle>())) ?? 0
            if count == 0 { SampleData.load(into: context) }
        }
        DefaultPresets.installIfNeeded(context)
        OwnerUpdates.applyRubiconPurchase(context)
        OwnerUpdates.refineScheduleCategories(context)
        OwnerUpdates.applyMissingFactoryPlans(context)
        OwnerUpdates.applyExtendedWarrantyArgument(args, context)
    }

    /// iCloud sync when the app has the CloudKit entitlement and a signed-in account;
    /// otherwise a local store. Falls back to in-memory so the app always launches.
    static func makeContainer() -> ModelContainer {
        let schema = Schema(AppSchema.models)
        let useCloud = UserDefaults.standard.object(forKey: "iCloudSyncEnabled") as? Bool ?? true
        let inMemory = ProcessInfo.processInfo.arguments.contains("-inMemory")
        do {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory,
                                            cloudKitDatabase: useCloud && !inMemory ? .automatic : .none)
            return try ModelContainer(for: schema, configurations: config)
        } catch {
            print("CloudKit container failed (\(error)); using local store")
            do {
                let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
                return try ModelContainer(for: schema, configurations: config)
            } catch {
                let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
                return try! ModelContainer(for: schema, configurations: config)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(lock)
        }
        .modelContainer(container)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        application.registerForRemoteNotifications() // CloudKit change pushes
        QuickAction.install()
        return true
    }

    /// Home Screen shortcuts: a cold launch hands the shortcut over here; later ones go to the scene delegate.
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem, let action = QuickAction(shortcut: item) {
            QuickActionRouter.shared.pending = action
        }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

struct RootView: View {
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @AppStorage("appLockEnabled") private var lockEnabled = false
    @AppStorage("appearance") private var appearance = AppearanceMode.dark.rawValue
    @State private var quick = QuickActionRouter.shared

    var body: some View {
        ZStack {
            ContentView()
                .tint(Theme.accent)
                .preferredColorScheme((AppearanceMode(rawValue: appearance) ?? .dark).scheme)
            if lockEnabled && lock.isLocked {
                LockScreen()
                    .transition(.opacity)
            }
        }
        // Shortcut screens wait until the app is unlocked.
        .sheet(item: Binding(get: { lockEnabled && lock.isLocked ? nil : quick.pending },
                             set: { quick.pending = $0 })) { action in
            QuickActionSheet(action: action)
                .tint(Theme.accent)
                .preferredColorScheme((AppearanceMode(rawValue: appearance) ?? .dark).scheme)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                if lockEnabled { lock.isLocked = true }
                // Save, and drop reminders for anything deleted, before the app is suspended.
                try? context.save()
                NotificationManager.shared.rescheduleAll(context)
            }
            if phase == .active { NotificationManager.shared.rescheduleAll(context) }
        }
        .task { await OwnerUpdates.downloadRAV4Guides(context) }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-skipLock") || !lockEnabled { lock.isLocked = false }
            else if lockEnabled { lock.isLocked = true; await lock.unlock() }
        }
    }
}
