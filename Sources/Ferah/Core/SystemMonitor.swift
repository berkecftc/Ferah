import Foundation
import Darwin
import IOKit
import IOKit.ps
import AppKit

struct BatteryInfo: Equatable {
    var percent: Double
    var charging: Bool
    var onAC: Bool
    var minutesLeft: Int?
    var cycles: Int?
    var health: Double?
    var temperature: Double?
}

struct ProcessUsage: Identifiable, Equatable, Sendable {
    let pid: Int32
    let cpu: Double
    let memory: Int64
    let user: String
    let name: String
    var id: Int32 { pid }
}

@MainActor
final class SystemMonitor: ObservableObject {
    @Published private(set) var cpu: Double = 0
    @Published private(set) var cpuHistory: [Double] = Array(repeating: 0, count: 40)
    @Published private(set) var memoryUsed: Int64 = 0
    @Published private(set) var memoryTotal: Int64 = Int64(ProcessInfo.processInfo.physicalMemory)
    @Published private(set) var memoryPressure: Int = 1
    @Published private(set) var swapUsed: Int64 = 0
    @Published private(set) var diskTotal: Int64 = 0
    @Published private(set) var diskFree: Int64 = 0
    @Published private(set) var diskName = "Macintosh HD"
    @Published private(set) var battery: BatteryInfo?
    @Published private(set) var down: Double = 0
    @Published private(set) var up: Double = 0
    @Published private(set) var downHistory: [Double] = Array(repeating: 0, count: 40)
    @Published private(set) var upHistory: [Double] = Array(repeating: 0, count: 40)
    @Published private(set) var ipAddress: String = "—"
    @Published private(set) var topProcesses: [ProcessUsage] = []
    @Published private(set) var trashSize: Int64?
    @Published private(set) var uptime: TimeInterval = 0
    @Published private(set) var pressurePercent: Double = 0
    @Published private(set) var cpuTemperature: Double?
    @Published private(set) var devices: [BluetoothDevice] = []
    @Published private(set) var machineName = "Mac"
    @Published private(set) var chipName = ""
    @Published var speedTest: SpeedTestState = .idle
    @Published private(set) var batteryHealth: Double?

    private var timer: Timer?
    private var users = 0
    private var tick = 0
    private var prevCPU: (user: UInt32, sys: UInt32, idle: UInt32, nice: UInt32)?
    private var prevNet: (rx: UInt32, tx: UInt32, at: Date)?

    var memoryFraction: Double { memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0 }
    var diskUsedFraction: Double { diskTotal > 0 ? Double(diskTotal - diskFree) / Double(diskTotal) : 0 }

    func start() {
        users += 1
        guard timer == nil else { return }
        refresh(full: true)
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh(full: false) }
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { timer?.invalidate(); timer = nil; prevNet = nil }
    }

    func refresh(full: Bool) {
        tick += 1
        sampleCPU()
        sampleMemory()
        sampleNetwork()
        uptime = ProcessInfo.processInfo.systemUptime
        if full || tick % 3 == 0 {
            Task.detached(priority: .utility) {
                let t = TempSensors.cpuTemperature()
                await MainActor.run { self.cpuTemperature = t }
            }
        }
        if full || tick % 15 == 0 {
            Task.detached(priority: .utility) {
                let d = Hardware.bluetoothDevices()
                await MainActor.run { self.devices = d }
            }
        }
        if full || tick % 60 == 0 {
            Task.detached(priority: .utility) {
                let h = Hardware.batteryMaximumCapacity()
                await MainActor.run { self.batteryHealth = h }
            }
        }
        if machineName == "Mac" && (full || tick % 30 == 0) {
            Task.detached(priority: .utility) {
                let m = Hardware.machine()
                await MainActor.run { self.machineName = m.name; self.chipName = m.chip }
            }
        }
        if full || tick % 5 == 0 {
            let v = FileOps.volumeInfo()
            diskTotal = v.total; diskFree = v.free; diskName = v.name
            battery = Self.readBattery()
            ipAddress = Self.primaryIP() ?? "—"
            Task.detached(priority: .utility) {
                let size = FileOps.trashSize()
                await MainActor.run { self.trashSize = size }
            }
        }
        if full || tick % 2 == 0 {
            Task.detached(priority: .utility) {
                let procs = Self.processes(limit: 6)
                await MainActor.run { self.topProcesses = procs }
            }
        }
    }

    func runSpeedTest() {
        guard speedTest != .running else { return }
        speedTest = .running
        Task.detached(priority: .userInitiated) {
            let r = SpeedTest.run()
            await MainActor.run { self.speedTest = r.map { .done(down: $0.down, up: $0.up) } ?? .failed }
        }
    }

    // MARK: CPU

    private func sampleCPU() {
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var info = host_cpu_load_info_data_t()
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &size)
            }
        }
        guard r == KERN_SUCCESS else { return }
        let t = info.cpu_ticks
        let now = (user: t.0, sys: t.1, idle: t.2, nice: t.3)
        if let p = prevCPU {
            let u = Double(now.user &- p.user), s = Double(now.sys &- p.sys)
            let i = Double(now.idle &- p.idle), n = Double(now.nice &- p.nice)
            let total = u + s + i + n
            if total > 0 {
                cpu = (u + s + n) / total
                cpuHistory = Array((cpuHistory + [cpu]).suffix(40))
            }
        }
        prevCPU = now
    }

    // MARK: Memory

    private func sampleMemory() {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return }
        let page = Int64(vm_kernel_page_size)
        let app = Int64(stats.internal_page_count) - Int64(stats.purgeable_count)
        memoryUsed = (app + Int64(stats.wire_count) + Int64(stats.compressor_page_count)) * page

        var level: Int32 = 1
        var len = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &len, nil, 0) == 0 {
            memoryPressure = Int(level)
        }
        var free: Int32 = 0
        var flen = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_level", &free, &flen, nil, 0) == 0 {
            pressurePercent = max(0, min(1, Double(100 - free) / 100))
        }
        var swap = xsw_usage()
        var slen = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &slen, nil, 0) == 0 {
            swapUsed = Int64(swap.xsu_used)
        }
    }

    // MARK: Network

    private func sampleNetwork() {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return }
        defer { freeifaddrs(ifaddr) }
        var rx: UInt32 = 0, tx: UInt32 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let ifa = p.pointee
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
               String(cString: ifa.ifa_name).hasPrefix("en"), let data = ifa.ifa_data {
                let d = data.assumingMemoryBound(to: if_data.self).pointee
                rx = rx &+ d.ifi_ibytes
                tx = tx &+ d.ifi_obytes
            }
            ptr = ifa.ifa_next
        }
        let now = Date()
        if let p = prevNet {
            let dt = max(0.5, now.timeIntervalSince(p.at))
            down = Double(rx &- p.rx) / dt
            up = Double(tx &- p.tx) / dt
            downHistory = Array((downHistory + [down]).suffix(40))
            upHistory = Array((upHistory + [up]).suffix(40))
        }
        prevNet = (rx, tx, now)
    }

    nonisolated static func primaryIP() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let ifa = p.pointee
            let name = String(cString: ifa.ifa_name)
            if let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET), name.hasPrefix("en") {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    return String(cString: host)
                }
            }
            ptr = ifa.ifa_next
        }
        return nil
    }

    // MARK: Battery

    nonisolated static func readBattery() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        var info: BatteryInfo?
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let tte = d[kIOPSTimeToEmptyKey] as? Int
            info = BatteryInfo(percent: max > 0 ? Double(cur) / Double(max) : 0,
                               charging: d[kIOPSIsChargingKey] as? Bool ?? false,
                               onAC: (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue,
                               minutesLeft: (tte ?? -1) > 0 ? tte : nil)
        }
        guard var result = info else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            func prop(_ key: String) -> Int? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? Int
            }
            result.cycles = prop("CycleCount")
            if let design = prop("DesignCapacity"), design > 0,
               let raw = prop("AppleRawMaxCapacity") ?? prop("NominalChargeCapacity") {
                result.health = min(1, Double(raw) / Double(design))
            }
            if let t = prop("Temperature") { result.temperature = Double(t) / 100 }
        }
        return result
    }

    // MARK: Processes

    nonisolated static func processes(limit: Int, sortByMemory: Bool = false) -> [ProcessUsage] {
        let r = Shell.run("/bin/ps", ["-Aceo", "pid=,pcpu=,rss=,user=,comm=", sortByMemory ? "-m" : "-r"])
        var out: [ProcessUsage] = []
        for line in r.out.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true)
            guard parts.count == 5, let pid = Int32(parts[0]), let cpu = Double(parts[1].replacingOccurrences(of: ",", with: ".")),
                  let rss = Int64(parts[2]) else { continue }
            let name = String(parts[4])
            if name == "ps" || name == "kernel_task" && sortByMemory { continue }
            out.append(ProcessUsage(pid: pid, cpu: cpu, memory: rss * 1024, user: String(parts[3]), name: name))
            if out.count >= limit { break }
        }
        return out
    }
}
