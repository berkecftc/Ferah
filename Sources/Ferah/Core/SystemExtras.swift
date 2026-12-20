import Foundation
import Darwin
import IOKit

// MARK: - CPU temperature (Apple Silicon HID sensors)

enum TempSensors {
    private typealias ClientCreate = @convention(c) (CFAllocator?) -> UnsafeMutableRawPointer?
    private typealias SetMatching = @convention(c) (UnsafeMutableRawPointer, CFDictionary) -> Int32
    private typealias CopyServices = @convention(c) (UnsafeMutableRawPointer) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (UnsafeRawPointer, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEvent = @convention(c) (UnsafeRawPointer, Int64, Int32, Int64) -> UnsafeMutableRawPointer?
    private typealias GetFloat = @convention(c) (UnsafeMutableRawPointer, Int32) -> Double

    private static let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    private static func sym<T>(_ name: String, _ type: T.Type) -> T? {
        guard let handle, let p = dlsym(handle, name) else { return nil }
        return unsafeBitCast(p, to: type)
    }

    private static let client: UnsafeMutableRawPointer? = {
        guard let create = sym("IOHIDEventSystemClientCreate", ClientCreate.self),
              let setMatching = sym("IOHIDEventSystemClientSetMatching", SetMatching.self),
              let c = create(kCFAllocatorDefault) else { return nil }
        let match: [String: Int] = ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 5]
        _ = setMatching(c, match as CFDictionary)
        return c
    }()

    /// The die ("tdie") and device ("tdev") sensors, looked up once; the list never changes while running.
    private static let sensors: (services: CFArray, die: [Int], other: [Int])? = {
        guard let client,
              let copyServices = sym("IOHIDEventSystemClientCopyServices", CopyServices.self),
              let copyProperty = sym("IOHIDServiceClientCopyProperty", CopyProperty.self),
              let services = copyServices(client)?.takeRetainedValue() else { return nil }
        var die: [Int] = [], other: [Int] = []
        for i in 0..<CFArrayGetCount(services) {
            guard let service = CFArrayGetValueAtIndex(services, i) else { continue }
            let name = (copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String) ?? ""
            if name.contains("tdie") { die.append(i) } else if name.contains("tdev") { other.append(i) }
        }
        return (services, die, other)
    }()

    private static let copyEvent = sym("IOHIDServiceClientCopyEvent", CopyEvent.self)
    private static let getFloat = sym("IOHIDEventGetFloatValue", GetFloat.self)

    /// CPU temperature in °C: the average of the performance-core sensors in the SMC (the same
    /// source most Mac monitors use), falling back to the SoC's HID sensors.
    static func cpuTemperature() -> Double? {
        SMC.shared?.cpuTemperature() ?? hidTemperature()
    }

    /// Hottest CPU die sensor from the HID event system.
    private static func hidTemperature() -> Double? {
        guard let sensors, let copyEvent, let getFloat else { return nil }
        let kTemperature: Int64 = 15
        func read(_ indices: [Int]) -> [Double] {
            indices.compactMap { i -> Double? in
                guard let service = CFArrayGetValueAtIndex(sensors.services, i),
                      let event = copyEvent(service, kTemperature, 0, 0) else { return nil }
                let value = getFloat(event, Int32(kTemperature << 16))
                Unmanaged<AnyObject>.fromOpaque(event).release()
                return value > 5 && value < 130 ? value : nil
            }
        }
        // The hottest die sensor tracks core load; averaging in the cooler SoC sensors hides it.
        if let hottest = read(sensors.die).max() { return hottest }
        return read(sensors.other).max()
    }
}

// MARK: - Hardware & Bluetooth

struct BluetoothDevice: Identifiable, Equatable, Sendable {
    let name: String
    let kind: String
    let battery: Int?
    var id: String { name }

    var symbol: String {
        switch kind.lowercased() {
        case let k where k.contains("mouse"): return "computermouse"
        case let k where k.contains("keyboard"): return "keyboard"
        case let k where k.contains("trackpad"): return "rectangle.and.hand.point.up.left"
        case let k where k.contains("headphone") || k.contains("headset"): return "headphones"
        case let k where k.contains("speaker"): return "hifispeaker"
        case let k where k.contains("phone"): return "iphone"
        case let k where k.contains("gamepad") || k.contains("game"): return "gamecontroller"
        default: return "dot.radiowaves.left.and.right"
        }
    }
}

enum Hardware {
    static func machine() -> (name: String, chip: String) {
        let r = Shell.run("/usr/sbin/system_profiler", ["SPHardwareDataType", "-json"])
        guard let data = r.out.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hw = (root["SPHardwareDataType"] as? [[String: Any]])?.first else { return ("Mac", "") }
        return (hw["machine_name"] as? String ?? "Mac", hw["chip_type"] as? String ?? hw["cpu_type"] as? String ?? "")
    }

    /// The "Maximum Capacity" figure macOS shows in System Settings › Battery, as a fraction.
    static func batteryMaximumCapacity() -> Double? {
        let r = Shell.run("/usr/sbin/system_profiler", ["SPPowerDataType", "-json"])
        guard let data = r.out.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["SPPowerDataType"] as? [[String: Any]] else { return nil }
        for item in items {
            if let health = item["sppower_battery_health_info"] as? [String: Any],
               let text = health["sppower_battery_health_maximum_capacity"] as? String,
               let value = Double(text.filter(\.isNumber)) {
                return value / 100
            }
        }
        return nil
    }

    static func bluetoothDevices() -> [BluetoothDevice] {
        let r = Shell.run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"])
        guard let data = r.out.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let bt = (root["SPBluetoothDataType"] as? [[String: Any]])?.first,
              let connected = bt["device_connected"] as? [[String: Any]] else { return [] }
        var out: [BluetoothDevice] = []
        for entry in connected {
            for (name, value) in entry {
                let info = value as? [String: Any] ?? [:]
                let batteryText = (info["device_batteryLevelMain"] ?? info["device_batteryLevelLeft"] ?? info["device_batteryLevel"]) as? String
                let battery = batteryText.flatMap { Int($0.filter(\.isNumber)) }
                out.append(BluetoothDevice(name: name, kind: info["device_minorType"] as? String ?? "", battery: battery))
            }
        }
        return out
    }
}

// MARK: - Speed test (macOS networkQuality)

enum SpeedTestState: Equatable {
    case idle
    case running
    case done(down: Double, up: Double)
    case failed
}

enum SpeedTest {
    /// Returns download and upload throughput in bits per second.
    static func run() -> (down: Double, up: Double)? {
        let r = Shell.run("/usr/bin/networkQuality", ["-c"])
        guard let start = r.out.firstIndex(of: "{"),
              let data = String(r.out[start...]).data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let down = (json["dl_throughput"] as? NSNumber)?.doubleValue ?? 0
        let up = (json["ul_throughput"] as? NSNumber)?.doubleValue ?? 0
        return down > 0 || up > 0 ? (down, up) : nil
    }

    static func format(_ bps: Double) -> String {
        bps >= 1_000_000_000 ? String(format: "%.1f Gb/sn", bps / 1e9) : String(format: "%.0f Mb/sn", bps / 1e6)
    }
}

// MARK: - SMC

/// Minimal reader for the System Management Controller's float temperature keys.
final class SMC: @unchecked Sendable {
    static let shared = SMC()

    private struct Param {
        var key: UInt32 = 0
        var vers = (UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt16(0))
        var pLimit = (UInt16(0), UInt16(0), UInt32(0), UInt32(0), UInt32(0))
        // Explicit padding: a Swift tuple is not padded to its alignment like the C struct is.
        var keyInfo = (size: UInt32(0), type: UInt32(0), attributes: UInt8(0), p1: UInt8(0), p2: UInt8(0), p3: UInt8(0))
        var result: UInt8 = 0, status: UInt8 = 0, command: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: (UInt64, UInt64, UInt64, UInt64) = (0, 0, 0, 0)
    }

    private let connection: io_connect_t
    private let lock = NSLock()
    private let keys: [UInt32]

    private init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var conn: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == KERN_SUCCESS else { return nil }
        connection = conn
        keys = Self.performanceCoreKeys().map(Self.fourCC)
        guard MemoryLayout<Param>.stride == 80 else { return nil }
    }

    deinit { IOServiceClose(connection) }

    /// Performance-core sensor keys differ between chip generations.
    private static func performanceCoreKeys() -> [String] {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        let brand = String(cString: buf)
        if brand.contains("Apple M1") { return ["Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b"] }
        if brand.contains("Apple M2") { return ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f", "Tp0j"] }
        if brand.contains("Apple") { return ["Tp01", "Tp05", "Tp09", "Tp0D", "Tp0V", "Tp0Y", "Tp0b", "Tp0e"] }
        return ["TC0P", "TC0D", "TC0E", "TC0F"] // Intel
    }

    func cpuTemperature() -> Double? {
        lock.lock(); defer { lock.unlock() }
        let values = keys.compactMap(read).filter { $0 > 5 && $0 < 130 }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private func call(_ input: inout Param) -> Param? {
        var output = Param()
        var size = MemoryLayout<Param>.stride
        let r = IOConnectCallStructMethod(connection, 2, &input, MemoryLayout<Param>.stride, &output, &size)
        return r == KERN_SUCCESS && output.result == 0 ? output : nil
    }

    private func read(_ key: UInt32) -> Double? {
        var info = Param(); info.key = key; info.command = 9
        guard let i = call(&info), i.keyInfo.size > 0 else { return nil }
        var input = Param(); input.key = key; input.keyInfo.size = i.keyInfo.size; input.command = 5
        guard let out = call(&input) else { return nil }
        var raw = out.bytes.0
        switch i.keyInfo.type {
        case Self.fourCC("flt "):
            return Double(withUnsafeBytes(of: &raw) { $0.load(as: Float.self) })
        case Self.fourCC("sp78"):
            let b = withUnsafeBytes(of: &raw) { [$0[0], $0[1]] }
            return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1]))) / 256
        default:
            return nil
        }
    }

    private static func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
