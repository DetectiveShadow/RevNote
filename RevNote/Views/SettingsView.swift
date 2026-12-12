import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppLock.self) private var lock
    @AppStorage("appLockEnabled") private var lockEnabled = false
    @AppStorage(OdometerNudge.enabledKey) private var odoNudge = true
    @AppStorage(OdometerNudge.daysKey) private var odoDays = OdometerNudge.defaultDays
    @AppStorage(OdometerNudge.hourKey) private var odoHour = OdometerNudge.defaultHour
    @AppStorage("iCloudSyncEnabled") private var iCloudSync = true
    @AppStorage("appearance") private var appearance = AppearanceMode.dark.rawValue
    @Query(sort: \ExpensePreset.name) private var presets: [ExpensePreset]

    @State private var backupURL: URL?
    @State private var showImporter = false
    @State private var pendingRestore: Data?
    @State private var message: String?
    @State private var confirmDeleteAll = false
    @State private var showPresetEditor = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 6) {
                        RevNoteWordmark(size: 34)
                        Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                Section {
                    Toggle("Remind Me to Update Mileage", isOn: $odoNudge)
                    if odoNudge {
                        Stepper("Every \(odoDays) Days", value: $odoDays, in: 3...60)
                        Picker("At", selection: $odoHour) {
                            ForEach(6..<23) { h in
                                Text(Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: .now)!
                                        .formatted(date: .omitted, time: .shortened)).tag(h)
                            }
                        }
                    }
                } header: {
                    Text("Mileage Check-In")
                } footer: {
                    Text("If a vehicle's odometer hasn't been updated in this many days, RevNote reminds you to enter it. Logging fuel or a service with the odometer counts as an update.")
                }
                .onChange(of: odoNudge) { NotificationManager.shared.rescheduleAll(context) }
                .onChange(of: odoDays) { NotificationManager.shared.rescheduleAll(context) }
                .onChange(of: odoHour) { NotificationManager.shared.rescheduleAll(context) }
                Section {
                    Button {
                        Task {
                            let ok = await NotificationManager.shared.sendTest()
                            message = ok ? "A test notification will appear in about 5 seconds." : "Notifications are turned off for RevNote. Turn them on in the iPhone Settings app under Notifications."
                        }
                    } label: { Label("Send a Test Notification", systemImage: "bell.and.waves.left.and.right") }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("RevNote reminds you about maintenance (a week before the date, or as you near the mileage), appointments (the evening before and again before you go), expiring documents, insurance and registration, and warranties ending.")
                }
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                }
                Section {
                    ForEach(Palette.all) { palette in
                        Button {
                            withAnimation { PaletteStore.shared.current = palette }
                        } label: {
                            HStack(spacing: 12) {
                                PaletteSwatch(palette: palette)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(palette.name).foregroundStyle(.primary)
                                    Text(palette.blurb).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if PaletteStore.shared.current == palette {
                                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.accent)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Color Scheme")
                } footer: {
                    Text("Every scheme keeps amber for \"due soon\" and red for \"overdue\", like the warning lights in a car.")
                }
                Section {
                    Toggle("Require \(AppLock.biometryName)", isOn: Binding(
                        get: { lockEnabled },
                        set: { newValue in
                            if newValue {
                                Task {
                                    // Confirm the user can authenticate before turning the lock on.
                                    lock.isLocked = true
                                    await lock.unlock()
                                    lockEnabled = !lock.isLocked
                                    lock.isLocked = false
                                }
                            } else {
                                lockEnabled = false
                            }
                        }))
                    .disabled(!AppLock.canAuthenticate)
                } header: { Text("Privacy") } footer: {
                    Text(AppLock.canAuthenticate ? "Locks RevNote whenever it goes to the background."
                         : "Set a device passcode to use the app lock.")
                }

                Section {
                    Toggle("Sync With iCloud", isOn: $iCloudSync)
                    LabeledContent("iCloud Account", value: FileManager.default.ubiquityIdentityToken == nil ? "Not signed in" : "Signed in")
                } header: { Text("iCloud") } footer: {
                    Text("Records sync privately across your devices through your iCloud account. Changing this takes effect next launch.")
                }

                Section {
                    Button { makeBackup() } label: { Label("Create Backup File", systemImage: "externaldrive.badge.plus") }
                    if let backupURL {
                        ShareLink(item: backupURL) { Label("Save or Share Backup", systemImage: "square.and.arrow.up") }
                    }
                    Button { showImporter = true } label: { Label("Restore from Backup…", systemImage: "arrow.counterclockwise") }
                } header: { Text("Backup") } footer: {
                    Text("A backup is a single file with every record and receipt. Save it to Files or iCloud Drive.")
                }

                Section("Expense Presets") {
                    ForEach(presets) { p in
                        LabeledContent(p.name, value: p.amount > 0 ? Fmt.money(p.amount) : p.category.label)
                    }
                    .onDelete { $0.forEach { context.delete(presets[$0]) } }
                    Button { showPresetEditor = true } label: { Label("Add Preset", systemImage: "plus") }
                }

                Section("Data") {
                    Button("Load Sample Data") {
                        SampleData.load(into: context)
                        message = "Sample vehicles added."
                    }
                    Button("Delete All Data", role: .destructive) { confirmDeleteAll = true }
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    Text("All features are included. Your data stays in your iCloud account and on your devices.")
                        .font(.footnote).foregroundStyle(.secondary)
                } header: { Text("About RevNote") }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                pendingRestore = try? Data(contentsOf: url)
                if pendingRestore == nil { message = "Couldn't read that file." }
            }
            .confirmationDialog("Restore Backup", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                                titleVisibility: .visible) {
                Button("Merge with Current Data") { restore(replace: false) }
                Button("Replace All Current Data", role: .destructive) { restore(replace: true) }
            } message: { Text("Merging skips vehicles that already exist.") }
            .confirmationDialog("Delete Everything?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Delete All Data", role: .destructive) {
                    SampleData.deleteAll(context)
                    message = "All data deleted."
                }
            } message: { Text("This removes every vehicle, record and receipt from this device and iCloud. It can't be undone; make a backup first.") }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {}
            .sheet(isPresented: $showPresetEditor) { PresetEditView() }
        }
    }

    private func makeBackup() {
        do {
            let data = try BackupService.export(context)
            backupURL = ReportGenerator.writeTemp(data, name: "RevNote Backup \(Date.now.formatted(.iso8601.year().month().day())).json")
        } catch {
            message = "Backup failed: \(error.localizedDescription)"
        }
    }

    private func restore(replace: Bool) {
        guard let data = pendingRestore else { return }
        pendingRestore = nil
        do {
            let n = try BackupService.restore(data, into: context, replace: replace)
            NotificationManager.shared.rescheduleAll(context)
            message = "Restored \(n) vehicle\(n == 1 ? "" : "s")."
        } catch {
            message = "That file isn't a valid RevNote backup."
        }
    }
}

struct PresetEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var category: ExpenseCategory = .other
    @State private var amount: Double?
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Category", selection: $category) { ForEach(ExpenseCategory.allCases) { Text($0.label).tag($0) } }
                TextField("Default amount (optional)", value: $amount, format: .number).decimalField()
            }
            .navigationTitle("New Preset")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commitEditing {
                        context.insert(ExpensePreset(name: name, category: category, amount: amount ?? 0))
                        dismiss()
                    } }
                    .disabled(name.isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
