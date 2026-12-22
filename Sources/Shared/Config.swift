import Foundation

enum FanMode: String, Codable, CaseIterable, Identifiable {
    case auto, fixed, curve
    var id: String { rawValue }
    var label: String { ["auto": "System auto", "fixed": "Fixed speed", "curve": "Temperature curve"][rawValue]! }
}

enum SensorSource: String, Codable, CaseIterable, Identifiable {
    case cpu, gpu, hottest
    var id: String { rawValue }
    var label: String { ["cpu": "CPU", "gpu": "GPU", "hottest": "Hottest sensor"][rawValue]! }
}

struct Preset: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var mode: FanMode
    var fixedPercent: Double = 50       // 0–100 of the fan's min…max range
    var sensor: SensorSource = .gpu
    var lowTemp: Double = 50            // at or below → lowPercent
    var highTemp: Double = 85           // at or above → highPercent
    var lowPercent: Double = 0
    var highPercent: Double = 100

    /// Percent of range (0–100) to run at, or nil for system control.
    func targetPercent(_ s: Sensors) -> Double? {
        switch mode {
        case .auto: return nil
        case .fixed: return fixedPercent
        case .curve:
            let t = [SensorSource.cpu: s.cpu, .gpu: s.gpu, .hottest: s.hottest][sensor]! ?? s.hottest
            guard let t, highTemp > lowTemp else { return nil }
            let f = min(max((t - lowTemp) / (highTemp - lowTemp), 0), 1)
            return lowPercent + f * (highPercent - lowPercent)
        }
    }
}

struct FanConfig: Codable {
    var activePreset: UUID
    var presets: [Preset]

    static let directory = URL(fileURLWithPath: "/Users/Shared/FanGenius")
    static let url = directory.appendingPathComponent("config.json")

    static var defaults: FanConfig {
        let auto = Preset(name: "Auto", mode: .auto)
        return FanConfig(activePreset: auto.id, presets: [
            auto,
            Preset(name: "Quiet", mode: .curve, lowTemp: 60, highTemp: 95, lowPercent: 0, highPercent: 70),
            Preset(name: "Balanced", mode: .curve, lowTemp: 50, highTemp: 85),
            Preset(name: "Cool", mode: .curve, lowTemp: 40, highTemp: 75, lowPercent: 20, highPercent: 100),
            Preset(name: "Full blast", mode: .fixed, fixedPercent: 100),
        ])
    }

    var active: Preset? { presets.first { $0.id == activePreset } }

    static func load() -> FanConfig? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(FanConfig.self, from: $0) }
    }

    func save() throws {
        try FileManager.default.createDirectory(at: FanConfig.directory, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(self).write(to: FanConfig.url, options: .atomic)
    }
}
