import Foundation

@MainActor
enum ResourceMonitorTests {
    static func runAll() {
        assert(ResourceSampler.cpuFraction(previous: [0, 0, 0, 0], current: [20, 10, 70, 0]) == 0.3)
        assert(ResourceSampler.cpuFraction(previous: [1, 2, 3, 4], current: [1, 2, 3, 4]) == nil)
        assert(ResourceSampler.cpuFraction(previous: [], current: []) == nil)
        assert(ResourceSampler.cpuFraction(previous: [UInt32.max, 0, UInt32.max, 0], current: [0, 0, 0, 0]) == 0.5)

        let path = "/Applications/Example.app/Contents/MacOS/Example"
        let helper = "/Applications/Example.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper"
        assert(ResourceSampler.appPath(helper) == "/Applications/Example.app")
        assert(ResourceSampler.appPath("/usr/bin/test") == nil)
        let records = [
            ProcessMemorySample(pid: 1, bytes: 500, path: path),
            ProcessMemorySample(pid: 2, bytes: 250, path: helper),
            ProcessMemorySample(pid: 3, bytes: 1000, path: "/Applications/Other.app/Contents/MacOS/Other"),
            ProcessMemorySample(pid: 4, bytes: 5000, path: "/usr/bin/tool"),
            ProcessMemorySample(pid: 5, bytes: 5000, path: "/Applications/BatteryBar.app/Contents/MacOS/BatteryBar"),
            ProcessMemorySample(pid: 6, bytes: 0, path: path)
        ]
        let memory = ResourceSampler.appMemory(records)
        assert(memory == [
            AppMemorySample(path: "/Applications/Other.app", bytes: 1000, processes: 1),
            AppMemorySample(path: "/Applications/Example.app", bytes: 750, processes: 2)
        ])
        assert(ResourceSampler.appMemory([]).isEmpty)
        assert(ResourceSampler.appMemory([records[5]]).isEmpty)
        let changed = ResourceSampler.appMemory([ProcessMemorySample(pid: 1, bytes: 50, path: path)])
        assert(changed[0].bytes == 50 && changed[0].processes == 1)
        assert(ResourceReading(memoryUsed: 4, memoryTotal: 16).memoryFraction == 0.25)
        print("CPU normalization, memory grouping/ranking, current snapshots and missing-data tests passed.")
    }
}
