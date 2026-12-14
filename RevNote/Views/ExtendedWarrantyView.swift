import SwiftUI
import SwiftData

/// Opens the extended-warranty editor; used on the Service tab, the factory plan page and the vehicle form.
struct ExtendedWarrantyButton: View {
    let vehicle: Vehicle
    @State private var editing = false

    var body: some View {
        Button { editing = true } label: {
            Label(vehicle.extendedWarranty == nil ? "Add Extended Warranty" : "Edit Extended Warranty",
                  systemImage: vehicle.extendedWarranty == nil ? "plus" : "pencil")
        }
        .sheet(isPresented: $editing) { ExtendedWarrantyEditView(vehicle: vehicle) }
    }
}

struct ExtendedWarrantyEditView: View {
    let vehicle: Vehicle
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var years = 5
    @State private var miles: Double?
    @State private var deductible: Double?
    @State private var notes = ""
    @State private var fromPurchase = false
    @State private var start = Date.now
    @State private var startMiles: Double?
    @State private var confirmRemove = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Coverage") {
                    Stepper(years == 0 ? "No Time Limit" : years == 1 ? "1 Year" : "\(years) Years", value: $years, in: 0...15)
                    LabeledContent("Miles") {
                        TextField("No limit", value: $miles, format: .number)
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Deductible") {
                        TextField("Not set", value: $deductible, format: .currency(code: vehicle.currencyCode).precision(.fractionLength(0...2)))
                            .decimalField().multilineTextAlignment(.trailing)
                    }
                }
                Section {
                    Picker("Counts From", selection: $fromPurchase) {
                        Text("When It Was New").tag(false)
                        Text("When Plan Started").tag(true)
                    }
                    if fromPurchase {
                        DatePicker("Plan Start", selection: $start, displayedComponents: .date)
                        LabeledContent("Odometer at Start") {
                            TextField("0", value: $startMiles, format: .number)
                                .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        }
                    }
                } footer: {
                    Text(summary)
                }
                Section("Details") {
                    TextField("Plan name, provider, contract number, phone", text: $notes, axis: .vertical)
                }
                if vehicle.extendedWarranty != nil {
                    Section {
                        Button("Remove Extended Warranty", role: .destructive) { confirmRemove = true }
                    }
                }
            }
            .navigationTitle("Extended Warranty")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commitEditing(then: save) }.disabled(years == 0 && (miles ?? 0) <= 0)
                }
            }
            .confirmationDialog("Remove this extended warranty?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive, action: remove)
            }
            .onAppear(perform: load)
        }
    }

    /// Spells out where coverage ends, so it can be checked against the contract.
    private var summary: String {
        var ends: [String] = []
        if years > 0 {
            if let from = fromPurchase ? start : vehicle.warrantyStart,
               let end = Calendar.current.date(byAdding: .year, value: years, to: from) {
                ends.append(Fmt.date(end))
            } else {
                ends.append("\(years) years after the in-service date (not set yet)")
            }
        }
        if let m = miles, m > 0 { ends.append("\(Fmt.number((fromPurchase ? startMiles ?? 0 : 0) + m)) mi on the odometer") }
        guard !ends.isEmpty else { return "Enter years, miles or both." }
        return "Coverage ends " + ends.joined(separator: " or at ") + (ends.count > 1 ? ", whichever comes first." : ".")
            + " Your contract says which start applies."
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        startMiles = vehicle.odometer
        notes = vehicle.extendedWarrantyNotes
        deductible = vehicle.extendedWarrantyDeductible
        guard vehicle.extendedWarranty != nil else { return }
        years = vehicle.extendedWarrantyYears
        miles = vehicle.extendedWarrantyMiles > 0 ? vehicle.extendedWarrantyMiles : nil
        if let s = vehicle.extendedWarrantyStart {
            fromPurchase = true; start = s; startMiles = vehicle.extendedWarrantyStartMiles
        }
    }

    private func save() {
        guard years > 0 || (miles ?? 0) > 0 else { return }
        vehicle.extendedWarrantyYears = years
        vehicle.extendedWarrantyMiles = max(miles ?? 0, 0)
        vehicle.extendedWarrantyDeductible = deductible
        vehicle.extendedWarrantyNotes = notes
        vehicle.extendedWarrantyStart = fromPurchase ? start : nil
        vehicle.extendedWarrantyStartMiles = fromPurchase ? startMiles ?? 0 : 0
        finish()
    }

    private func remove() {
        vehicle.extendedWarrantyYears = 0
        vehicle.extendedWarrantyMiles = 0
        vehicle.extendedWarrantyDeductible = nil
        vehicle.extendedWarrantyNotes = ""
        vehicle.extendedWarrantyStart = nil
        vehicle.extendedWarrantyStartMiles = 0
        finish()
    }

    private func finish() {
        try? context.save()
        NotificationManager.shared.checkMileage(for: vehicle)
        NotificationManager.shared.rescheduleAll(context)
        dismiss()
    }
}
