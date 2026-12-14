import SwiftUI
import SwiftData
import QuickLook

/// The Docs tab: insurance cards, owner's manuals and other papers, one vehicle at a time.
struct DocsView: View {
    @Query(filter: #Predicate<Vehicle> { !$0.isRetired }, sort: \Vehicle.createdAt) private var vehicles: [Vehicle]
    @State private var selectedID: UUID?
    @State private var addingInsurance = false
    @State private var addingDocument: DocumentType?

    private var vehicle: Vehicle? { vehicles.first { $0.id == selectedID } ?? vehicles.first }

    var body: some View {
        NavigationStack {
            Group {
                if let v = vehicle {
                    VehicleDocsList(vehicle: v, picker: vehicles.count > 1 ? AnyView(chips) : nil)
                } else {
                    EmptyStateView(title: "No Vehicles", message: "Add a vehicle in the Garage to store its documents.", symbol: "folder")
                }
            }
            .background(Theme.bg)
            .navigationTitle("Docs")
            .toolbar {
                if vehicle != nil {
                    Menu {
                        Button { addingInsurance = true } label: { Label("Insurance Card", systemImage: "shield.lefthalf.filled") }
                        ForEach(DocumentType.paperTypes) { t in
                            Button { addingDocument = t } label: { Label(t.label, systemImage: t.symbol) }
                        }
                    } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                    .accessibilityLabel("Add document")
                }
            }
            .sheet(isPresented: $addingInsurance) { if let v = vehicle { InsuranceCardEditView(document: nil, vehicle: v) } }
            .sheet(item: $addingDocument) { t in if let v = vehicle { DocumentEditView(document: nil, vehicle: v, initialType: t) } }
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(vehicles) { v in
                    FilterChip(title: v.displayName, selected: vehicle?.id == v.id) { selectedID = v.id }
                }
            }
        }
    }
}

struct VehicleDocsList: View {
    let vehicle: Vehicle
    var picker: AnyView?
    @Environment(\.modelContext) private var context
    @State private var editingInsurance: VehicleDocument?
    @State private var editingDoc: VehicleDocument?
    @State private var showingCard: VehicleDocument?
    @State private var addingInsurance = false
    @State private var switchingInsurer = false
    @State private var addingDocument: DocumentType?
    @State private var previewURL: URL?
    @State private var downloads = ManualDownloads()

    /// The card in force first, then any renewal that hasn't started yet.
    private var insurance: [VehicleDocument] { vehicle.insuranceCards.filter { !$0.isPastInsurance }.reversed() }
    private var pastInsurance: [VehicleDocument] { vehicle.insuranceCards.filter(\.isPastInsurance) }
    private var others: [VehicleDocument] {
        vehicle.allDocuments.filter { $0.type != .insurance && $0.sourceURL.isEmpty }.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        List {
            if let picker { Section { picker }.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }

            Section {
                ForEach(insurance) { d in
                    InsuranceCardView(document: d, vehicle: vehicle)
                        .onTapGesture { showingCard = d }
                        .contextMenu {
                            Button { editingInsurance = d } label: { Label("Edit", systemImage: "pencil") }
                            Button(role: .destructive) { context.delete(d) } label: { Label("Delete", systemImage: "trash") }
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }
                if insurance.isEmpty {
                    Button { addingInsurance = true } label: {
                        Label("Add Insurance Card", systemImage: "plus.rectangle.on.rectangle")
                    }
                } else {
                    Menu {
                        ForEach(insurance) { d in
                            Button { editingInsurance = d } label: {
                                Label(insurance.count > 1 ? "Edit \(d.title) (\(Fmt.date(d.insuranceStart)))" : "Edit This Card", systemImage: "pencil")
                            }
                        }
                        Button { addingInsurance = true } label: { Label("Add Renewal", systemImage: "arrow.clockwise") }
                        Button { switchingInsurer = true } label: { Label("New Insurance Company", systemImage: "arrow.left.arrow.right") }
                    } label: {
                        Label("Update Insurance", systemImage: "square.and.pencil")
                    }
                }
                if !pastInsurance.isEmpty {
                    DisclosureGroup("Past Cards (\(pastInsurance.count))") {
                        ForEach(pastInsurance) { d in
                            Button { editingInsurance = d } label: { DocumentRow(document: d) }
                        }
                        .onDelete { idx in idx.map { pastInsurance[$0] }.forEach(context.delete) }
                    }
                }
            } header: {
                Text("Insurance")
            } footer: {
                if !insurance.isEmpty { Text("Tap a card to show it full screen, for example at a traffic stop. A renewal or new company replaces the old card, which moves to Past Cards.") }
            }

            if let profile = FactoryCatalog.profile(for: vehicle) {
                Section {
                    ForEach(profile.manuals(for: vehicle)) { m in
                        ManualRow(manual: m, vehicle: vehicle, matchesVIN: profile.manual(forVIN: vehicle.vin) == m,
                                  downloads: downloads, open: open)
                    }
                    FactoryPlanLink(vehicle: vehicle, profile: profile)
                } header: {
                    Text("Owner's Manual & Warranty")
                } footer: {
                    Text("Official PDFs from \(profile.make). Downloaded copies are saved in RevNote and work offline.")
                }
            } else {
                Section("Owner's Manual") {
                    Text("RevNote has factory manuals for the 2025 Jeep Wrangler 4xe and 2024 Toyota RAV4 Hybrid. For other vehicles, add the manual PDF with the + button.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(others) { d in
                    Button { editingDoc = d } label: { DocumentRow(document: d) }
                }
                .onDelete { idx in idx.forEach { context.delete(others[$0]) } }
                Menu {
                    ForEach(DocumentType.paperTypes) { t in
                        Button { addingDocument = t } label: { Label(t.label, systemImage: t.symbol) }
                    }
                } label: {
                    Label("Add Document", systemImage: "doc.badge.plus")
                }
            } header: {
                Text("Documents")
            } footer: {
                Text("Registration, title, inspection, warranty and other papers. Take a photo, scan it, or pick a PDF from Files.")
            }
        }
        .scrollContentBackground(.hidden)
        .sheet(item: $editingInsurance) { InsuranceCardEditView(document: $0, vehicle: vehicle) }
        .sheet(isPresented: $addingInsurance) { InsuranceCardEditView(document: nil, vehicle: vehicle) }
        .sheet(isPresented: $switchingInsurer) { InsuranceCardEditView(document: nil, vehicle: vehicle, startBlank: true) }
        .sheet(item: $editingDoc) { DocumentEditView(document: $0, vehicle: vehicle) }
        .sheet(item: $addingDocument) { DocumentEditView(document: nil, vehicle: vehicle, initialType: $0) }
        .fullScreenCover(item: $showingCard) { InsuranceCardFullScreen(document: $0, vehicle: vehicle) }
        .quickLookPreview($previewURL)
    }

    private func open(_ doc: VehicleDocument) { previewURL = doc.previewFile() }
}

extension FactoryProfile {
    /// When the VIN decides the edition, only that owner's manual plus the booklets.
    func manuals(for vehicle: Vehicle) -> [FactoryManual] {
        guard let pick = manual(forVIN: vehicle.vin) else { return manuals }
        return manuals.filter { $0 == pick || !$0.isOwnersManual }
    }
}

extension VehicleDocument {
    /// A temporary copy of the first attachment for Quick Look.
    func previewFile() -> URL? {
        attachments?.first.flatMap { AttachmentsSection.writeTemp(DraftAttachment(existing: $0)) }
    }
}

struct DocumentRow: View {
    let document: VehicleDocument
    var body: some View {
        HStack {
            Image(systemName: document.type.symbol).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading) {
                Text(document.title.isEmpty ? document.type.label : document.title).foregroundStyle(.primary)
                if let e = document.expiryDate {
                    Text(e < .now ? "Expired \(Fmt.date(e))" : "Expires \(Fmt.date(e))")
                        .font(.caption).foregroundStyle(e < .now ? Theme.alert : .secondary)
                }
            }
            Spacer()
            if let n = document.attachments?.count, n > 0 {
                Label("\(n)", systemImage: "paperclip").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Manuals

@Observable
final class ManualDownloads {
    var inProgress: Set<String> = []
    var errors: [String: String] = [:]

    @MainActor
    func download(_ m: FactoryManual, for vehicle: Vehicle, context: ModelContext) async {
        guard let url = URL(string: m.url), !inProgress.contains(m.url) else { return }
        inProgress.insert(m.url)
        errors[m.url] = nil
        defer { inProgress.remove(m.url) }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, data.starts(with: Array("%PDF".utf8)) else {
                errors[m.url] = "The manufacturer's server didn't return a PDF. Try again later."
                return
            }
            let doc = VehicleDocument(title: m.title, type: m.isWarrantyGuide ? .warranty : .manual)
            doc.sourceURL = m.url
            doc.notes = m.appliesTo
            context.insert(doc)
            doc.vehicle = vehicle
            let a = Attachment(filename: url.lastPathComponent, contentType: "application/pdf", data: data)
            context.insert(a)
            a.document = doc
            try? context.save()
        } catch {
            errors[m.url] = error.localizedDescription
        }
    }
}

struct ManualRow: View {
    let manual: FactoryManual
    let vehicle: Vehicle
    let matchesVIN: Bool
    let downloads: ManualDownloads
    let open: (VehicleDocument) -> Void
    @Environment(\.modelContext) private var context

    private var saved: VehicleDocument? { vehicle.allDocuments.first { $0.sourceURL == manual.url } }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: manual.isWarrantyGuide ? "checkmark.shield" : manual.isQuickGuide ? "bolt.fill" : "book.closed.fill")
                .font(.title3).foregroundStyle(Theme.accent).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(manual.title).font(.subheadline.weight(.semibold))
                Text(manual.appliesTo).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    if matchesVIN { Chip(text: "Matches your VIN", symbol: "checkmark", tint: Theme.ok) }
                    Text(saved != nil ? "Saved on this device" : "PDF · \(Fmt.number(manual.megabytes, digits: 1)) MB")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let e = downloads.errors[manual.url] { Text(e).font(.caption2).foregroundStyle(Theme.alert) }
            }
            Spacer(minLength: 4)
            if let saved {
                Button("Open") { open(saved) }.buttonStyle(.borderedProminent).controlSize(.small)
            } else if downloads.inProgress.contains(manual.url) {
                ProgressView()
            } else {
                Button {
                    Task { await downloads.download(manual, for: vehicle, context: context) }
                } label: { Image(systemName: "arrow.down.circle.fill").font(.title2) }
                .buttonStyle(.borderless)
                .accessibilityLabel("Download \(manual.title)")
            }
        }
        .padding(.vertical, 2)
        .swipeActions {
            if let saved {
                Button(role: .destructive) { context.delete(saved) } label: { Label("Remove Download", systemImage: "trash") }
            }
        }
    }
}

// MARK: - Insurance cards

struct InsuranceCardView: View {
    let document: VehicleDocument
    let vehicle: Vehicle

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AUTO INSURANCE ID CARD").font(.system(size: 9, weight: .heavy)).tracking(1.2).foregroundStyle(.white.opacity(0.6))
                    Text(document.insurer.isEmpty ? (document.title.isEmpty ? "Insurance" : document.title) : document.insurer)
                        .font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                }
                Spacer()
                Image(systemName: "shield.lefthalf.filled").font(.title2).foregroundStyle(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("POLICY").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                Text(document.policyNumber.isEmpty ? "—" : document.policyNumber)
                    .font(.system(size: 18, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            HStack(alignment: .bottom) {
                field("VEHICLE", vehicle.subtitle.isEmpty ? vehicle.displayName : vehicle.subtitle)
                Spacer()
                field("EFFECTIVE", document.effectiveDate.map { $0.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year()) } ?? "—")
                field("EXPIRES", document.expiryDate.map { $0.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year()) } ?? "—",
                      color: expiredColor)
            }
            if !vehicle.vin.isEmpty {
                Text("VIN \(vehicle.vin)").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Theme.cluster
                LinearGradient(colors: [Theme.accent.opacity(0.35), .clear], startPoint: .topTrailing, endPoint: .bottomLeading)
                Image("LogoGlyph").resizable().scaledToFit().frame(width: 150).opacity(0.07).offset(x: 110, y: 30)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.1)))
        .overlay(alignment: .topTrailing) {
            if let n = document.attachments?.count, n > 0 {
                Label("\(n) photo\(n == 1 ? "" : "s")", systemImage: "photo").font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule()).padding(10).offset(y: 44)
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    private var expiredColor: Color {
        guard let e = document.expiryDate else { return .white }
        return e < .now ? Theme.alert : e < Calendar.current.date(byAdding: .day, value: 30, to: .now)! ? Theme.warn : .white
    }
    private func field(_ label: String, _ value: String, color: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.5))
            Text(value).font(.caption.weight(.semibold)).foregroundStyle(color).lineLimit(1)
        }
    }
}

struct InsuranceCardFullScreen: View {
    let document: VehicleDocument
    let vehicle: Vehicle
    @Environment(\.dismiss) private var dismiss
    @State private var previewURL: URL?
    @State private var editing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    InsuranceCardView(document: document, vehicle: vehicle)
                    ForEach(document.attachments ?? []) { a in
                        if let d = a.data, let img = UIImage(data: d) {
                            Image(uiImage: img).resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .onTapGesture { previewURL = AttachmentsSection.writeTemp(DraftAttachment(existing: a)) }
                        } else {
                            Button { previewURL = AttachmentsSection.writeTemp(DraftAttachment(existing: a)) } label: {
                                Label(a.filename, systemImage: "doc.richtext")
                            }
                        }
                    }
                    if !document.claimsPhone.isEmpty,
                       let url = URL(string: "tel:\(document.claimsPhone.filter { $0.isNumber || $0 == "+" })") {
                        Link(destination: url) {
                            Label("Call claims: \(document.claimsPhone)", systemImage: "phone.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    if !document.notes.isEmpty { Text(document.notes).font(.footnote).foregroundStyle(.secondary) }
                }
                .padding()
            }
            .background(Theme.bg)
            .navigationTitle("Insurance Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Edit") { editing = true } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $editing) { InsuranceCardEditView(document: document, vehicle: vehicle) }
            .quickLookPreview($previewURL)
            .onAppear { UIScreen.main.brightness = max(UIScreen.main.brightness, 0.8) }
        }
    }
}

struct InsuranceCardEditView: View {
    let document: VehicleDocument?
    let vehicle: Vehicle
    /// A new company: don't carry over the last card's details.
    var startBlank = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var insurer = ""
    @State private var policy = ""
    @State private var effective = Date.now
    @State private var expiry = Calendar.current.date(byAdding: .month, value: 6, to: .now)!
    @State private var remind = true
    @State private var phone = ""
    @State private var notes = ""
    @State private var drafts: [DraftAttachment] = []
    @State private var picker = AttachmentPicker()
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Insurance company", text: $insurer)
                    TextField("Policy number", text: $policy).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    DatePicker("Effective", selection: $effective, displayedComponents: .date)
                    DatePicker("Expires", selection: $expiry, displayedComponents: .date)
                    Toggle("Remind Me 2 Weeks Before It Expires", isOn: $remind)
                    TextField("Claims phone", text: $phone).keyboardType(.phonePad)
                }
                AttachmentsSection(drafts: $drafts, picker: picker, title: "Card Photos (Front & Back)")
                Section("Notes") { TextField("Agent, coverage, roadside assistance…", text: $notes, axis: .vertical) }
            }
            .attachmentPickers(picker, drafts: $drafts)
            .navigationTitle(document == nil ? "New Insurance Card" : "Insurance Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { commitEditing(then: save) }.disabled(insurer.isEmpty && policy.isEmpty && drafts.isEmpty) }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let d = document {
                    insurer = d.insurer.isEmpty ? d.title : d.insurer; policy = d.policyNumber
                    effective = d.effectiveDate ?? d.createdAt; expiry = d.expiryDate ?? expiry
                    remind = d.remindBeforeExpiry; phone = d.claimsPhone; notes = d.notes
                    drafts = (d.attachments ?? []).map(DraftAttachment.init(existing:))
                } else if !startBlank, let last = vehicle.insuranceCards.first {
                    // Renewals usually keep the same company and policy number.
                    insurer = last.insurer; policy = last.policyNumber; phone = last.claimsPhone
                    if let e = last.expiryDate { effective = e; expiry = Calendar.current.date(byAdding: .month, value: 6, to: e)! }
                }
            }
        }
    }

    private func save() {
        let d = document ?? VehicleDocument(type: .insurance)
        if document == nil { context.insert(d); d.vehicle = vehicle }
        d.type = .insurance
        d.insurer = insurer; d.title = insurer.isEmpty ? "Insurance card" : insurer
        d.policyNumber = policy; d.effectiveDate = effective; d.expiryDate = expiry
        d.remindBeforeExpiry = remind; d.claimsPhone = phone; d.notes = notes
        DraftAttachment.sync(drafts, current: d.attachments ?? [], context: context) { $0.document = d }
        Task {
            _ = await NotificationManager.shared.requestAuthorization()
            NotificationManager.shared.rescheduleAll(context)
        }
        dismiss()
    }
}
