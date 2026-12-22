import SwiftUI

// Presets and sensors stay in Celsius; only the display is Fahrenheit.
func toF(_ c: Double) -> Double { c * 9 / 5 + 32 }
func toC(_ f: Double) -> Double { (f - 32) * 5 / 9 }

@MainActor
final class Model: ObservableObject {
    @Published var config: FanConfig
    @Published var fans: [Fan] = []
    @Published var sensors = Sensors()
    @Published var serviceInstalled = false

    private let smc = try? SMC()
    private var keys: [String] = []
    private var timer: Timer?

    init() {
        config = FanConfig.load() ?? FanConfig.defaults
        if FanConfig.load() == nil { try? config.save() }
        keys = smc?.temperatureKeys() ?? []
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        guard let smc else { return }
        fans = smc.fans()
        sensors = smc.sensors(keys: keys)
        serviceInstalled = FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/com.fangenius.daemon.plist")
    }

    func activate(_ p: Preset) { config.activePreset = p.id; save() }
    func save() { try? config.save() }

    var menuTitle: String {
        sensors.gpu.map { "\(Int(toF($0).rounded()))°F" } ?? "–"
    }
}

@main
struct FanGeniusApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        MenuBarExtra {
            MenuView().environmentObject(model)
        } label: {
            Label(model.menuTitle, systemImage: "fan")
                .labelStyle(.titleAndIcon)
        }
        .menuBarExtraStyle(.window)

        Window("Fan Genius Presets", id: "presets") {
            PresetEditor().environmentObject(model)
        }
        .windowResizability(.contentSize)
    }
}

struct MenuView: View {
    @EnvironmentObject var model: Model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.serviceInstalled {
                Text("Fan service not installed — run install.sh to enable control. Monitoring still works.")
                    .font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.fans, id: \.index) { fan in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Fan \(fan.index + 1)").bold()
                        Spacer()
                        Text("\(Int(fan.actual.rounded())) RPM").monospacedDigit()
                    }
                    ProgressView(value: min(max(fan.actual - fan.min, 0), fan.max - fan.min), total: max(fan.max - fan.min, 1))
                    Text("\(Int(fan.min))–\(Int(fan.max)) RPM").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                row("CPU", model.sensors.cpu)
                row("GPU", model.sensors.gpu)
                row("Hottest", model.sensors.hottest)
            }
            Divider()
            Text("Preset").font(.caption).foregroundStyle(.secondary)
            ForEach(model.config.presets) { p in
                Button { model.activate(p) } label: {
                    HStack {
                        Image(systemName: p.id == model.config.activePreset ? "checkmark.circle.fill" : "circle")
                        Text(p.name)
                        Spacer()
                        Text(p.mode.label).font(.caption).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Divider()
            HStack {
                Button("Edit presets…") {
                    openWindow(id: "presets"); NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 290)
    }

    @ViewBuilder private func row(_ name: String, _ v: Double?) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            Text(v.map { String(format: "%.1f °F", toF($0)) } ?? "–").monospacedDigit()
        }
    }
}

struct PresetEditor: View {
    @EnvironmentObject var model: Model
    @State private var selection: UUID?

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(model.config.presets) { Text($0.name).tag($0.id) }
                }
                HStack {
                    Button { add() } label: { Image(systemName: "plus") }
                    Button { remove() } label: { Image(systemName: "minus") }
                        .disabled(selection == nil || model.config.presets.count <= 1)
                    Spacer()
                }.buttonStyle(.borderless).padding(6)
            }
            .frame(minWidth: 160, maxWidth: 200)

            if let i = model.config.presets.firstIndex(where: { $0.id == selection }) {
                PresetForm(preset: $model.config.presets[i], current: model.sensors)
                    .onChange(of: model.config.presets[i]) { _, _ in model.save() }
            } else {
                Text("Select a preset").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 620, height: 420)
        .onAppear { selection = selection ?? model.config.activePreset }
    }

    private func add() {
        let p = Preset(name: "Custom \(model.config.presets.count + 1)", mode: .curve)
        model.config.presets.append(p); selection = p.id; model.save()
    }

    private func remove() {
        model.config.presets.removeAll { $0.id == selection }
        if model.config.active == nil { model.config.activePreset = model.config.presets[0].id }
        selection = model.config.presets.first?.id; model.save()
    }
}

struct PresetForm: View {
    @Binding var preset: Preset
    let current: Sensors

    var body: some View {
        Form {
            TextField("Name", text: $preset.name)
            Picker("Mode", selection: $preset.mode) {
                ForEach(FanMode.allCases) { Text($0.label).tag($0) }
            }
            switch preset.mode {
            case .auto:
                Text("macOS controls the fan.").foregroundStyle(.secondary)
            case .fixed:
                slider("Speed", $preset.fixedPercent, 0...100, "%")
            case .curve:
                Text("Follows GPU temperature.").foregroundStyle(.secondary)
                slider("Low temp", fahrenheit($preset.lowTemp), 86...212, "°F")
                slider("Speed at low temp", $preset.lowPercent, 0...100, "%")
                slider("High temp", fahrenheit($preset.highTemp), 86...221, "°F")
                slider("Speed at high temp", $preset.highPercent, 0...100, "%")
                if let pct = preset.targetPercent(current) {
                    Text("Right now this would run at \(Int(pct))% of range.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("If the hottest sensor stays above 221 °F, the fan ramps to full speed, whatever the preset.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(minWidth: 400)
    }

    private func fahrenheit(_ c: Binding<Double>) -> Binding<Double> {
        Binding(get: { toF(c.wrappedValue).rounded() }, set: { c.wrappedValue = toC($0) })
    }

    private func slider(_ label: String, _ v: Binding<Double>, _ r: ClosedRange<Double>, _ unit: String) -> some View {
        LabeledContent(label) {
            HStack {
                Slider(value: v, in: r, step: 1)
                Text("\(Int(v.wrappedValue))\(unit)").monospacedDigit().frame(width: 48, alignment: .trailing)
            }
        }
    }
}
