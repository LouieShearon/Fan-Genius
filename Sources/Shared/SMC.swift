import Foundation
import IOKit

enum SMCError: Error { case notFound, openFailed(kern_return_t), call(kern_return_t, UInt8) }

/// Minimal AppleSMC client: read/write keys, enumerate sensors.
final class SMC {
    private var conn: io_connect_t = 0
    private var infoCache: [UInt32: SMCKeyInfo] = [:]

    init() throws {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard svc != 0 else { throw SMCError.notFound }
        defer { IOObjectRelease(svc) }
        let kr = IOServiceOpen(svc, mach_task_self_, 0, &conn)
        guard kr == kIOReturnSuccess else { throw SMCError.openFailed(kr) }
    }
    deinit { IOServiceClose(conn) }

    static func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
    static func string(_ v: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8((v >> $0) & 0xff) }, encoding: .ascii) ?? "????"
    }

    private func call(_ input: inout SMCParam) throws -> SMCParam {
        var output = SMCParam()
        var outSize = MemoryLayout<SMCParam>.stride
        let kr = IOConnectCallStructMethod(conn, 2, &input, MemoryLayout<SMCParam>.stride, &output, &outSize)
        guard kr == kIOReturnSuccess, output.result == 0 else { throw SMCError.call(kr, output.result) }
        return output
    }

    func info(_ key: UInt32) throws -> SMCKeyInfo {
        if let i = infoCache[key] { return i }
        var p = SMCParam(); p.key = key; p.data8 = 9
        let i = try call(&p).keyInfo
        infoCache[key] = i
        return i
    }

    func read(_ name: String) throws -> (type: String, bytes: [UInt8]) {
        let key = SMC.fourCC(name)
        let i = try info(key)
        var p = SMCParam(); p.key = key; p.keyInfo.dataSize = i.dataSize; p.data8 = 5
        let out = try call(&p)
        let bytes = withUnsafeBytes(of: out.bytes) { Array($0.prefix(Int(i.dataSize))) }
        return (SMC.string(i.dataType), bytes)
    }

    func write(_ name: String, _ bytes: [UInt8]) throws {
        let key = SMC.fourCC(name)
        let i = try info(key)
        var p = SMCParam(); p.key = key; p.keyInfo.dataSize = i.dataSize; p.data8 = 6
        withUnsafeMutableBytes(of: &p.bytes) { buf in
            for (n, b) in bytes.prefix(Int(i.dataSize)).enumerated() { buf[n] = b }
        }
        _ = try call(&p)
    }

    /// Decodes the numeric SMC types we care about.
    func number(_ name: String) -> Double? {
        guard let (type, b) = try? read(name), !b.isEmpty else { return nil }
        switch type {
        case "flt " where b.count == 4:
            return Double(Float(bitPattern: UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24))
        case "ui8 ": return Double(b[0])
        case "ui16" where b.count == 2: return Double(UInt16(b[0]) << 8 | UInt16(b[1]))
        case "ui32" where b.count == 4: return Double(UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3]))
        case "fpe2" where b.count == 2: return Double(UInt16(b[0]) << 8 | UInt16(b[1])) / 4
        case "sp78" where b.count == 2: return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1]))) / 256
        default: return nil
        }
    }

    func writeFloat(_ name: String, _ v: Float) throws {
        let bits = v.bitPattern
        try write(name, [0, 8, 16, 24].map { UInt8((bits >> $0) & 0xff) })
    }

    func allKeys() -> [String] {
        guard let count = number("#KEY") else { return [] }
        return (0..<UInt32(count)).compactMap { idx in
            var p = SMCParam(); p.data8 = 8; p.data32 = idx
            return (try? call(&p)).map { SMC.string($0.key) }
        }
    }
}

// MARK: - Fans and sensors

struct Fan { let index: Int; let min: Double; let max: Double; var actual: Double }

struct Sensors {
    var cpu: Double?   // hottest CPU die sensor
    var gpu: Double?
    var hottest: Double?
}

extension SMC {
    var fanCount: Int { Int(number("FNum") ?? 0) }

    func fans() -> [Fan] {
        (0..<fanCount).map { i in
            Fan(index: i, min: number("F\(i)Mn") ?? 0, max: number("F\(i)Mx") ?? 0, actual: number("F\(i)Ac") ?? 0)
        }
    }

    /// Temperature keys that decode to plausible values. Found once, then polled.
    func temperatureKeys() -> [String] {
        allKeys().filter { $0.hasPrefix("T") }.filter { k in
            guard let v = number(k) else { return false }
            return v > 10 && v < 125
        }
    }

    func sensors(keys: [String]) -> Sensors {
        var cpu: [Double] = [], gpu: [Double] = [], all: [Double] = []
        for k in keys {
            guard let v = number(k), v > 10, v < 125 else { continue }
            all.append(v)
            if k.hasPrefix("Tp") || k.hasPrefix("Te") { cpu.append(v) }
            if k.hasPrefix("Tg") { gpu.append(v) }
        }
        return Sensors(cpu: cpu.max(), gpu: gpu.max(), hottest: all.max())
    }

    /// Apple Silicon needs the fan test flag set before manual mode sticks.
    func setManual(fan i: Int, rpm: Double) throws {
        let modeKey = (try? info(SMC.fourCC("F\(i)md"))) != nil ? "F\(i)md" : "F\(i)Md"
        if (number(modeKey) ?? 0) != 1 {
            try? write("Ftst", [1])
            var tries = 0
            while true {
                do { try write(modeKey, [1]); break } catch {
                    tries += 1
                    if tries > 20 { throw error }
                    usleep(250_000)
                }
            }
        }
        try writeFloat("F\(i)Tg", Float(rpm))
    }

    func setAuto() {
        for i in 0..<fanCount {
            let modeKey = (try? info(SMC.fourCC("F\(i)md"))) != nil ? "F\(i)md" : "F\(i)Md"
            try? write(modeKey, [0])
        }
        try? write("Ftst", [0])
    }
}
