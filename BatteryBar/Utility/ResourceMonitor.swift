import AppKit
import Darwin
import IOKit

// Sampling approaches adapted from wtop and Stats (MIT); see THIRD_PARTY_NOTICES.md.
struct ProcessMemorySample: Sendable {
    let pid: Int32
    let bytes: UInt64
    let path: String
}

struct AppMemorySample: Sendable, Equatable {
    let path: String
    var bytes: UInt64
    var processes: Int
}

struct ResourceReading: Sendable {
    var cpu: Double?
    var gpu: Double?
    var memoryUsed: Double?
    var memoryTotal: Double = Double(ProcessInfo.processInfo.physicalMemory)
    var apps: [AppMemorySample] = []
    var appMemoryReady = false
    var memoryFraction: Double? { memoryUsed.map { $0 / memoryTotal } }
}

actor ResourceSampler {
    private var previousCPU: [UInt32]?

    func sample() -> ResourceReading {
        var result = ResourceReading()
        let cpu = Self.cpuTicks()
        if let cpu, let previousCPU { result.cpu = Self.cpuFraction(previous: previousCPU, current: cpu) }
        previousCPU = cpu
        result.gpu = Self.gpuFraction()
        result.memoryUsed = Self.memoryUsed()
        if let processes = Self.processMemory() {
            result.apps = Self.appMemory(processes)
        }
        result.appMemoryReady = true
        return result
    }

    static func cpuFraction(previous: [UInt32], current: [UInt32]) -> Double? {
        guard previous.count == 4, current.count == 4 else { return nil }
        let delta = zip(current, previous).map { UInt64($0 &- $1) }
        let total = delta.reduce(0, +)
        guard total > 0 else { return nil }
        return Double(total - delta[Int(CPU_STATE_IDLE)]) / Double(total)
    }

    static func appPath(_ executable: String) -> String? {
        guard let range = executable.range(of: ".app/") else { return nil }
        return String(executable[..<range.lowerBound]) + ".app"
    }

    static func appMemory(_ processes: [ProcessMemorySample]) -> [AppMemorySample] {
        var groups: [String: AppMemorySample] = [:]
        for record in processes where record.bytes > 0 {
            guard let path = appPath(record.path),
                  (path as NSString).lastPathComponent != "BatteryBar.app" else { continue }
            var group = groups[path] ?? AppMemorySample(path: path, bytes: 0, processes: 0)
            group.bytes += record.bytes
            group.processes += 1
            groups[path] = group
        }
        return groups.values.sorted {
            $0.bytes == $1.bytes ? $0.path < $1.path : $0.bytes > $1.bytes
        }
    }

    private static func cpuTicks() -> [UInt32]? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        return [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]
    }

    private static func memoryUsed() -> Double? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let status = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let pages = Double(stats.active_count) + Double(stats.inactive_count) + Double(stats.speculative_count)
            + Double(stats.wire_count) + Double(stats.compressor_page_count)
            - Double(stats.purgeable_count) - Double(stats.external_page_count)
        return min(Double(ProcessInfo.processInfo.physicalMemory), max(0, pages * Double(vm_page_size)))
    }

    private static func gpuFraction() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString,
                kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
                let value = (stats["Device Utilization %"] ?? stats["GPU Activity(%)"]) as? NSNumber else { continue }
            let percentage = value.doubleValue
            if percentage.isFinite, (0...100).contains(percentage) { return percentage / 100 }
        }
        return nil
    }

    static func processMemory() -> [ProcessMemorySample]? {
        let capacity = proc_listallpids(nil, 0)
        guard capacity > 0 else { return nil }
        var pids = [Int32](repeating: 0, count: Int(capacity) + 128)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        guard count > 0 else { return nil }
        var result: [ProcessMemorySample] = []
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        for pid in pids.prefix(min(Int(count), pids.count)) where pid > 0 {
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0, proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { continue }
            result.append(ProcessMemorySample(pid: pid, bytes: usage.ri_phys_footprint,
                path: String(cString: path)))
        }
        return result
    }
}

struct AppMemoryRow: Identifiable {
    let id: String
    let name: String
    let icon: NSImage
    let bytes: UInt64
    let fraction: Double
    let processes: Int
}

@MainActor
final class ResourceMonitor: ObservableObject {
    @Published private(set) var reading = ResourceReading()
    @Published private(set) var apps: [AppMemoryRow] = []
    private var task: Task<Void, Never>?

    func start() {
        guard task == nil else { return }
        reading = ResourceReading()
        apps = []
        let sampler = ResourceSampler()
        task = Task { [weak self] in
            while !Task.isCancelled {
                let reading = await sampler.sample()
                guard !Task.isCancelled, let self else { return }
                self.reading = reading
                self.apps = reading.apps.prefix(5).map { sample in
                    let url = URL(fileURLWithPath: sample.path)
                    let name = Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                        ?? Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleName") as? String
                        ?? url.deletingPathExtension().lastPathComponent
                    return AppMemoryRow(id: sample.path, name: name,
                        icon: NSWorkspace.shared.icon(forFile: sample.path), bytes: sample.bytes,
                        fraction: Double(sample.bytes) / reading.memoryTotal, processes: sample.processes)
                }
                do { try await Task.sleep(nanoseconds: 5_000_000_000) }
                catch { return }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
