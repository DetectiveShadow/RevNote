import SwiftUI
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Text summary of a vehicle's history, used as context for the on-device model.
enum VehicleContext {
    static func describe(_ v: Vehicle) -> String {
        var lines = ["Vehicle: \(v.year) \(v.make) \(v.model) (\(v.kind.label)), odometer \(Fmt.distance(v.odometer, v.distanceUnit))."]
        if !v.engine.isEmpty { lines.append("Engine: \(v.engine).") }
        if !v.oilType.isEmpty { lines.append("Oil: \(v.oilType).") }
        let services = v.allServices.sorted { $0.date > $1.date }.prefix(25)
        if !services.isEmpty {
            lines.append("Recent services:")
            for s in services {
                lines.append("- \(Fmt.date(s.date)) at \(Fmt.distance(s.odometer, v.distanceUnit)): \(s.displayTitle) [\(s.category.label)]\(s.notes.isEmpty ? "" : " — \(s.notes)")")
            }
        }
        let due = v.allSchedules.filter { $0.status != .ok }
        if !due.isEmpty { lines.append("Due or overdue: " + due.map(\.title).joined(separator: ", ") + ".") }
        if !v.allFuel.isEmpty {
            lines.append("Average fuel economy: \(FuelStats.compute(v.allFuel, unit: v.distanceUnit).averageLabel).")
        }
        return lines.joined(separator: "\n")
    }
}

struct AssistantView: View {
    let vehicle: Vehicle
    var body: some View {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            OnDeviceAssistantView(vehicle: vehicle)
        } else {
            AssistantUnavailable(reason: "The vehicle assistant needs iOS 26 or later with Apple Intelligence.")
        }
        #else
        AssistantUnavailable(reason: "The vehicle assistant needs iOS 26 or later with Apple Intelligence.")
        #endif
    }
}

struct AssistantUnavailable: View {
    let reason: String
    var body: some View {
        ContentUnavailableView("Assistant unavailable", systemImage: "sparkles", description: Text(reason))
            .navigationTitle("Assistant")
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
struct OnDeviceAssistantView: View {
    let vehicle: Vehicle
    struct Message: Identifiable { let id = UUID(); let fromUser: Bool; var text: String }
    @State private var messages: [Message] = []
    @State private var input = ""
    @State private var session: LanguageModelSession?
    @State private var busy = false
    private let model = SystemLanguageModel.default

    private let suggestions = ["What maintenance is coming up?", "I hear a squeal when braking. What could it be?",
                               "How often should I rotate my tires?", "Summarize this vehicle's service history."]

    var body: some View {
        switch model.availability {
        case .available: chat
        case .unavailable(let reason):
            AssistantUnavailable(reason: Self.text(for: reason))
        }
    }

    static func text(for reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible: "This device doesn't support Apple Intelligence."
        case .appleIntelligenceNotEnabled: "Turn on Apple Intelligence in Settings to use the assistant."
        case .modelNotReady: "The on-device model is still downloading. Try again later."
        @unknown default: "The on-device model isn't available right now."
        }
    }

    private var chat: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if messages.isEmpty {
                            Text("Ask about maintenance, noises, symptoms or repairs. Answers use this vehicle's history and run entirely on your device.")
                                .font(.footnote).foregroundStyle(.secondary)
                            ForEach(suggestions, id: \.self) { s in
                                Button(s) { send(s) }.buttonStyle(.bordered).font(.footnote)
                            }
                        }
                        ForEach(messages) { m in
                            HStack {
                                if m.fromUser { Spacer(minLength: 40) }
                                Text(m.text.isEmpty ? "…" : m.text)
                                    .padding(10)
                                    .background(m.fromUser ? Theme.accent : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                                    .foregroundStyle(m.fromUser ? .white : .primary)
                                    .textSelection(.enabled)
                                if !m.fromUser { Spacer(minLength: 40) }
                            }
                            .id(m.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: messages.last?.text) { if let id = messages.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
            }
            HStack {
                TextField("Ask about your \(vehicle.make.isEmpty ? "vehicle" : vehicle.make)…", text: $input, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                Button { send(input) } label: { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || busy)
            }
            .padding()
        }
        .navigationTitle("Assistant")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func send(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        input = ""
        messages.append(Message(fromUser: true, text: q))
        messages.append(Message(fromUser: false, text: ""))
        let idx = messages.count - 1
        if session == nil {
            session = LanguageModelSession(instructions: """
            You are a friendly, practical automotive maintenance assistant inside a vehicle log app. \
            Use the owner's vehicle history below. Be concise. For anything safety-critical (brakes, steering, \
            warning lights, fluid leaks) recommend a qualified mechanic. Don't invent records that aren't listed.

            \(VehicleContext.describe(vehicle))
            """)
        }
        busy = true
        Task {
            do {
                let stream = session!.streamResponse(to: q)
                for try await partial in stream { messages[idx].text = partial.content }
            } catch {
                messages[idx].text = "Sorry, I couldn't answer that (\(error.localizedDescription))."
            }
            busy = false
        }
    }
}

@available(iOS 26.0, *)
@Generable
struct GeneratedSpecs {
    @Guide(description: "Engine description, e.g. '2.5L inline-4, 203 hp'")
    var engine: String
    @Guide(description: "Factory tire size, e.g. '225/65R17'")
    var tireSize: String
    @Guide(description: "Recommended cold tire pressure, e.g. '35 psi front / 35 psi rear'")
    var tirePressure: String
    @Guide(description: "Recommended engine oil grade and approximate capacity, e.g. '0W-20 synthetic, 4.8 qt'")
    var oilType: String
    @Guide(description: "Two or three other useful facts: fuel type, fuel tank capacity, coolant type, battery group size")
    var otherNotes: String
}
#endif

struct SpecSheetView: View {
    @Bindable var vehicle: Vehicle
    @State private var generating = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                TextField("Engine", text: $vehicle.engine)
                TextField("Tire size", text: $vehicle.tireSize)
                TextField("Tire pressure", text: $vehicle.tirePressure)
                TextField("Oil type", text: $vehicle.oilType)
                TextField("Notes", text: $vehicle.specNotes, axis: .vertical)
            } header: { Text("\(String(vehicle.year)) \(vehicle.make) \(vehicle.model)") }
            Section {
                Button {
                    generate()
                } label: {
                    HStack {
                        Label("Fill In with On-Device AI", systemImage: "sparkles")
                        if generating { Spacer(); ProgressView() }
                    }
                }
                .disabled(generating || vehicle.make.isEmpty)
                if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
            } footer: {
                Text("Generated specs are estimates from Apple's on-device model. Check them against your owner's manual.")
            }
        }
        .navigationTitle("Spec Sheet")
    }

    private func generate() {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else { error = "Needs iOS 26 or later."; return }
        guard case .available = SystemLanguageModel.default.availability else {
            error = "Apple Intelligence isn't available on this device."
            return
        }
        generating = true
        error = nil
        Task {
            do {
                let session = LanguageModelSession(instructions: "You provide typical factory specifications for vehicles. If unsure, give the most common configuration and say 'typical'.")
                let r = try await session.respond(to: "Specs for a \(vehicle.year) \(vehicle.make) \(vehicle.model) \(vehicle.engine)", generating: GeneratedSpecs.self)
                let s = r.content
                if vehicle.engine.isEmpty { vehicle.engine = s.engine }
                if vehicle.tireSize.isEmpty { vehicle.tireSize = s.tireSize }
                if vehicle.tirePressure.isEmpty { vehicle.tirePressure = s.tirePressure }
                if vehicle.oilType.isEmpty { vehicle.oilType = s.oilType }
                if vehicle.specNotes.isEmpty { vehicle.specNotes = s.otherNotes }
            } catch {
                self.error = error.localizedDescription
            }
            generating = false
        }
        #else
        error = "Needs iOS 26 or later with Apple Intelligence."
        #endif
    }
}
