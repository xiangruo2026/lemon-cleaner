import Darwin
import Foundation
import Network

struct PidUsage: Sendable {
    var pid: Int32
    var bytes: UInt64
}

struct Sample: Sendable {
    var cpuPercent: Double?
    var temperatureC: Double?
    var fanRPM: Double?
    var memoryUsed: UInt64
    var memoryTotal: UInt64
    var diskFree: UInt64
    var diskTotal: UInt64
    var netDown: Double
    var netUp: Double
    var sensorReady: Bool
    var top: [PidUsage]
}

private final class NetworkWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var satisfied = true
    private let monitor = NWPathMonitor()
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self.satisfied = path.status == .satisfied
            self.lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "io.github.xiangruo2026.ningmeng.network"))
    }

    var isSatisfied: Bool {
        lock.lock()
        defer { lock.unlock() }
        return satisfied
    }
}

actor SampleEngine {
    private let network = NetworkWatch()
    private var cpuPrevious: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?
    private var netPrevious: (rx: UInt64, tx: UInt64, time: Date)?
    private var smcReady = false
    private var nextSMCAttempt = Date.distantPast

    // Keys verified on Mac mini (Mac18,5, Apple M6). Tp* are the CPU
    // proximity/core sensors; Te* are the other core sensors. The headline
    // temperature is the median of the plausible Tp readings.
    private let m6TemperatureKeys = [
        "Te07", "Te08", "Te09", "Te0c", "Te0e", "Te0f", "Te0g", "Te0h", "Te0i",
        "Tp05", "Tp07", "Tp09", "Tp0A", "Tp0E", "Tp0G", "Tp0I", "Tp0L",
        "Tp0b", "Tp0d", "Tp0g", "Tp0j", "Tp0m", "Tp0o", "Tp0r", "Tp0t",
        "Tp0u", "Tp0w", "Tp0x", "Tp0y", "Tp0z",
    ]
    private let fallbackTemperatureKeys = ["TC0P", "Tp01", "Tp09", "Tp0D", "Te05", "Te0P"]

    func prepare() {
        network.start()
        _ = readCPU()
        if let totals = readNetTotals() {
            netPrevious = (totals.0, totals.1, Date())
        }
        _ = ensureSMC()
    }

    func sample(includeTopApps: Bool) -> Sample {
        let cpu = readCPU()
        let memory = readMemory()
        let disk = readDisk()
        let rates = readRates()
        let sensors = readSensors()
        let top = includeTopApps ? topPids(limit: 40) : []
        return Sample(
            cpuPercent: cpu,
            temperatureC: sensors.temperature,
            fanRPM: sensors.fan,
            memoryUsed: memory.used,
            memoryTotal: memory.total,
            diskFree: disk.free,
            diskTotal: disk.total,
            netDown: rates.down,
            netUp: rates.up,
            sensorReady: sensors.ready,
            top: top
        )
    }

    private func readCPU() -> Double? {
        guard let ticks = cpuTicks() else { return nil }
        defer { cpuPrevious = ticks }
        guard let previous = cpuPrevious else { return nil }
        let user = delta(ticks.user, previous.user)
        let system = delta(ticks.system, previous.system)
        let idle = delta(ticks.idle, previous.idle)
        let nice = delta(ticks.nice, previous.nice)
        let total = user &+ system &+ idle &+ nice
        guard total > 0 else { return nil }
        let busy = user &+ system &+ nice
        return min(100, max(0, Double(busy) / Double(total) * 100))
    }

    private func cpuTicks() -> (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let ticksField = info.cpu_ticks
        var ticks = [UInt32](repeating: 0, count: 4)
        withUnsafeBytes(of: ticksField) { raw in
            for index in 0..<4 where raw.count >= (index + 1) * 4 {
                ticks[index] = raw.load(fromByteOffset: index * 4, as: UInt32.self)
            }
        }
        return (ticks[0], ticks[1], ticks[2], ticks[3])
    }

    private func delta(_ now: UInt32, _ then: UInt32) -> UInt32 {
        now >= then ? now &- then : 0
    }

    private func readMemory() -> (used: UInt64, total: UInt64) {
        var total: UInt64 = 0
        var length = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &total, &length, nil, 0)

        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, total) }

        let page = UInt64(vm_kernel_page_size)
        let anonymous = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let app = anonymous > purgeable ? (anonymous &- purgeable) &* page : 0
        let wired = UInt64(stats.wire_count) &* page
        let compressed = UInt64(stats.compressor_page_count) &* page
        let used = min(app &+ wired &+ compressed, total == 0 ? UInt64.max : total)
        return (used, total)
    }

    private func readDisk() -> (free: UInt64, total: UInt64) {
        let url = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
        ]
        guard let values = try? url.resourceValues(forKeys: keys) else { return (0, 0) }
        let total = UInt64(max(0, values.volumeTotalCapacity ?? 0))
        let free: UInt64
        if let important = values.volumeAvailableCapacityForImportantUsage {
            free = UInt64(max(Int64(0), important))
        } else {
            free = UInt64(max(0, values.volumeAvailableCapacity ?? 0))
        }
        return (min(free, total == 0 ? free : total), total)
    }

    private func readRates() -> (down: Double, up: Double) {
        guard network.isSatisfied, let totals = readNetTotals() else {
            return (0, 0)
        }
        let now = Date()
        defer { netPrevious = (totals.0, totals.1, now) }
        guard let previous = netPrevious else { return (0, 0) }
        let dt = now.timeIntervalSince(previous.time)
        guard dt >= 0.3 else { return (0, 0) }
        let down = totals.0 >= previous.rx ? Double(totals.0 - previous.rx) / dt : 0
        let up = totals.1 >= previous.tx ? Double(totals.1 - previous.tx) / dt : 0
        return (down, up)
    }

    private func readNetTotals() -> (UInt64, UInt64)? {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else { return nil }
        defer { freeifaddrs(pointer) }
        var rx: UInt64 = 0
        var tx: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let item = cursor {
            let flags = Int32(item.pointee.ifa_flags)
            if (flags & IFF_LOOPBACK) == 0,
               let address = item.pointee.ifa_addr,
               address.pointee.sa_family == sa_family_t(AF_LINK),
               let data = item.pointee.ifa_data {
                let stats = data.assumingMemoryBound(to: if_data.self).pointee
                rx &+= UInt64(stats.ifi_ibytes)
                tx &+= UInt64(stats.ifi_obytes)
            }
            cursor = item.pointee.ifa_next
        }
        return (rx, tx)
    }

    private func readSensors() -> (temperature: Double?, fan: Double?, ready: Bool) {
        guard ensureSMC() else { return (nil, nil, false) }
        let temperature = readTemperature()
        let fan = readFan()
        return (temperature, fan, true)
    }

    private func ensureSMC() -> Bool {
        if smcReady { return true }
        guard Date() >= nextSMCAttempt else { return false }
        if nm_smc_open() {
            smcReady = true
            return true
        }
        nextSMCAttempt = Date().addingTimeInterval(60)
        return false
    }

    private func readTemperature() -> Double? {
        let primary = temperatureValues(keys: m6TemperatureKeys)
        if let value = medianTemperature(primary) {
            return value
        }
        return medianTemperature(temperatureValues(keys: fallbackTemperatureKeys))
    }

    private func temperatureValues(keys: [String]) -> [(key: String, value: Double)] {
        var values: [(String, Double)] = []
        for key in keys {
            var number = 0.0
            let ok = key.withCString { nm_smc_read($0, &number) }
            guard ok, number >= 10, number <= 120 else { continue }
            values.append((key, number))
        }
        return values
    }

    private func medianTemperature(_ values: [(key: String, value: Double)]) -> Double? {
        let proximity = values.filter { $0.key.hasPrefix("Tp") }.map(\.value)
        let chosen = proximity.isEmpty ? values.map(\.value) : proximity
        guard !chosen.isEmpty else { return nil }
        let sorted = chosen.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    private func readFan() -> Double? {
        var count = 0.0
        let fans: Int
        if "FNum".withCString({ nm_smc_read($0, &count) }), count >= 1, count <= 8 {
            fans = Int(count.rounded())
        } else {
            fans = 1
        }
        var best: Double?
        for index in 0..<fans {
            let key = "F\(index)Ac"
            var rpm = 0.0
            guard key.withCString({ nm_smc_read($0, &rpm) }) else { continue }
            guard rpm >= 0, rpm < 20_000 else { continue }
            best = max(best ?? 0, rpm)
        }
        return best
    }

    private func topPids(limit: Int) -> [PidUsage] {
        let probe = proc_listallpids(nil, 0)
        guard probe > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(probe) + 8)
        let written = pids.withUnsafeMutableBufferPointer { buffer -> Int32 in
            guard let base = buffer.baseAddress else { return 0 }
            return proc_listallpids(UnsafeMutableRawPointer(base), Int32(buffer.count * MemoryLayout<pid_t>.size))
        }
        let count = min(pids.count, max(0, Int(written)))
        var usages: [PidUsage] = []
        usages.reserveCapacity(min(count, 64))
        for pid in pids.prefix(count) where pid > 0 {
            var info = proc_taskinfo()
            let size = withUnsafeMutablePointer(to: &info) { pointer in
                proc_pidinfo(pid, PROC_PIDTASKINFO, 0, UnsafeMutableRawPointer(pointer), Int32(MemoryLayout<proc_taskinfo>.size))
            }
            guard size > 0 else { continue }
            let bytes = info.pti_resident_size
            guard bytes > 20 * 1024 * 1024 else { continue }
            usages.append(PidUsage(pid: pid, bytes: bytes))
        }
        usages.sort { $0.bytes > $1.bytes }
        if usages.count > limit {
            usages.removeLast(usages.count - limit)
        }
        return usages
    }
}
