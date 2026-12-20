import Foundation
import Darwin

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

    /// Hottest CPU die sensor in °C, or nil when the sensors are unavailable.
    static func cpuTemperature() -> Double? {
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
