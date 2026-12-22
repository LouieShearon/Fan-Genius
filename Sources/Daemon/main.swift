import Foundation
import IOKit.pwr_mgt

// Root service: applies the active preset every second and hands fans back
// to macOS when the preset is Auto, the Mac sleeps, or the service stops.

let tick = 1.0              // seconds between updates
let smoothing = 0.08        // temperature EMA weight per tick (~12 s time constant)
let rampUp = 35.0           // max RPM change per second, speeding up
let rampDown = 20.0         // max RPM change per second, slowing down
let emergencyOn = 105.0     // °C, smoothed hottest sensor → full speed
let emergencyOff = 95.0     // °C, back to the preset below this
let wakeHold = 20.0         // seconds to leave fans to macOS after waking

setvbuf(stdout, nil, _IOLBF, 0)
guard getuid() == 0 else { print("fangeniusd must run as root"); exit(1) }

let stamp = DateFormatter()
stamp.dateFormat = "yyyy-MM-dd HH:mm:ss"
func log(_ s: String) { print("\(stamp.string(from: Date())) \(s)") }

let smc = try SMC()
let keys = smc.temperatureKeys()
var manual = false
var emergency = false
var asleep = false
var holdUntil = Date()
var smooth: Sensors?
var rpm: [Int: Double] = [:]  // what we last asked each fan for

func releaseFans() {
    if manual { smc.setAuto(); manual = false; log("fans returned to system control") }
    rpm = [:]
}

func ema(_ old: Double?, _ new: Double?) -> Double? {
    guard let new else { return old }
    guard let old else { return new }
    return old + (new - old) * smoothing
}

// MARK: Sleep and wake

let kCanSleep: UInt32 = 0xE0000270, kWillSleep: UInt32 = 0xE0000280, kPoweredOn: UInt32 = 0xE0000300
var powerPort: io_connect_t = 0
var notifyPort: IONotificationPortRef?
var notifier: io_object_t = 0

powerPort = IORegisterForSystemPower(nil, &notifyPort, { _, _, type, arg in
    switch type {
    case kCanSleep:
        IOAllowPowerChange(powerPort, Int(bitPattern: arg))
    case kWillSleep:
        log("sleeping")
        asleep = true
        releaseFans()
        IOAllowPowerChange(powerPort, Int(bitPattern: arg))
    case kPoweredOn:
        log("woke")
        asleep = false
        holdUntil = Date().addingTimeInterval(wakeHold)
        smooth = nil
        emergency = false
    default: break
    }
}, &notifier)
IONotificationPortSetDispatchQueue(notifyPort, .main)

for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    src.setEventHandler { releaseFans(); exit(0) }
    src.resume()
    _ = Unmanaged.passRetained(src)
}

log("fangeniusd started: \(smc.fanCount) fan(s), \(keys.count) temperature sensors")

// MARK: Control loop

let timer = DispatchSource.makeTimerSource(queue: .main)
timer.schedule(deadline: .now(), repeating: tick)
timer.setEventHandler {
    guard !asleep, Date() >= holdUntil else { return }

    // Smooth temperatures so brief spikes don't move the fan.
    let raw = smc.sensors(keys: keys)
    smooth = Sensors(cpu: ema(smooth?.cpu, raw.cpu), gpu: ema(smooth?.gpu, raw.gpu), hottest: ema(smooth?.hottest, raw.hottest))
    let s = smooth!

    // Last-resort protection; macOS also throttles on its own.
    let hottest = s.hottest ?? 0
    if !emergency, hottest >= emergencyOn { emergency = true; log(String(format: "emergency: %.0f °C, full speed", hottest)) }
    if emergency, hottest < emergencyOff { emergency = false; log(String(format: "emergency cleared: %.0f °C", hottest)) }

    let pct = emergency ? 100 : FanConfig.load()?.active?.targetPercent(s)
    guard pct != nil || manual else { return }

    var settled = true
    for fan in smc.fans() {
        // Under Auto, ease down to the fan's minimum before handing back.
        let target = pct.map { fan.min + (fan.max - fan.min) * min(max($0, 0), 100) / 100 } ?? fan.min
        let from = rpm[fan.index] ?? fan.actual
        let up = emergency ? rampUp * 3 : rampUp
        let next = from + min(max(target - from, -rampDown * tick), up * tick)
        if pct == nil {
            if abs(next - target) > 50 { settled = false } else { continue }
        }
        if let last = rpm[fan.index], abs(last - next) < 1 { continue }
        do {
            try smc.setManual(fan: fan.index, rpm: next)
            if !manual { log("taking control: \(Int(from)) → \(Int(target)) RPM") }
            manual = true
            rpm[fan.index] = next
        } catch {
            log("fan \(fan.index): could not set \(Int(next)) RPM: \(error)")
        }
    }
    if pct == nil, settled { releaseFans() }
}
timer.resume()
dispatchMain()
