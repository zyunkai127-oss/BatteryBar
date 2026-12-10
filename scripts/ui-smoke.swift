import AppKit
import SwiftUI

@main
struct UISmoke {
    @MainActor
    static func main() throws {
        _ = NSApplication.shared
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let state = AppState(historyStore: HistoryStore(persistenceURL: temp.appendingPathComponent("history.json")))
        let checker = UpdateChecker()
        let resources = ResourceMonitor()
        if CommandLine.arguments.contains("--interactive") {
            NSApp.setActivationPolicy(.regular)
            let window = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 320, height: 850),
                styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "BatteryBar UI verification"
            window.contentView = NSHostingView(rootView: DetailPanel(appState: state, updateChecker: checker, resourceMonitor: resources)
                .frame(maxHeight: .infinity, alignment: .top))
            window.makeKeyAndOrderFront(nil)
            state.start()
            resources.start()
            NSApp.activate(ignoringOtherApps: true)
            NSApp.run()
            return
        }
        for connected in [false, true] {
            for soc in [0, 12, 13, 37, 38, 62, 63, 87, 88, 100] {
                let reading = BatteryService.reading(from: [
                    "CurrentCapacity": soc, "MaxCapacity": 100, "Voltage": 12000,
                    "Amperage": connected ? 1250 : -1083,
                    "ExternalConnected": connected, "IsCharging": connected,
                    "Temperature": 3032, "CycleCount": 120,
                    "DesignCapacity": 6000, "NominalChargeCapacity": 5700,
                    "PowerTelemetryData": ["SystemPowerIn": connected ? 28000 : 0]
                ])!
                let name = BatteryIcon.symbolName(soc, externalConnected: connected)
                assert(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
                assert(name.contains("bolt") == connected)
                let menu = MenuBarRenderer.renderLabel(reading)
                assert(menu.isTemplate && menu.representations.count == 2)
                assert(menu.size.height == 18 && menu.size.width < 70)
                assert(menu.accessibilityDescription!.contains("\(soc)%"))
                for (index, rep) in menu.representations.enumerated() {
                    assert(rep.pixelsWide == Int(menu.size.width) * (index + 1))
                    assert(rep.pixelsHigh == 18 * (index + 1))
                }
                guard soc == 88 else { continue }
                state.smoothedReading = reading
                for dark in [false, true] {
                    let view = NSHostingView(rootView: DetailPanel(appState: state, updateChecker: checker, resourceMonitor: resources)
                        .environment(\.colorScheme, dark ? .dark : .light)
                        .background(dark ? Color(white: 0.16) : Color.white))
                    view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    let size = view.fittingSize
                    assert(size.width == 320 && size.height < 460)
                    view.frame = NSRect(origin: .zero, size: size)
                    view.layoutSubtreeIfNeeded()
                    let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                    view.cacheDisplay(in: view.bounds, to: bitmap)
                    let stem = "\(connected ? "plugged" : "battery")-\(dark ? "dark" : "light")"
                    try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(stem + ".png"))
                    for rep in menu.representations {
                        let bitmap = rep as! NSBitmapImageRep
                        try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(stem + "-menu-\(rep.pixelsHigh).png"))
                    }
                    print("Rendered \(stem): \(size), \(bitmap.pixelsWide)x\(bitmap.pixelsHigh)")
                }
            }
        }
        if CommandLine.arguments.contains("--live") {
            let before = ResourceSampler.processMemory()!.first { $0.pid == getpid() }!.bytes
            let allocation = [UInt8](repeating: 0xA5, count: 64 * 1024 * 1024)
            withExtendedLifetime(allocation) {
                let after = ResourceSampler.processMemory()!.first { $0.pid == getpid() }!.bytes
                assert(after > before + 32 * 1024 * 1024)
            }
            print("Live process footprint responded to controlled memory allocation.")
            state.start()
            resources.start()
            RunLoop.main.run(until: Date().addingTimeInterval(11))
            state.prepareForTermination()
            resources.stop()
            assert(resources.reading.cpu.map { (0...1).contains($0) } == true)
            assert(resources.reading.gpu.map { (0...1).contains($0) } == true)
            assert(resources.reading.memoryFraction.map { (0...1).contains($0) } == true)
            assert(!resources.apps.isEmpty)
            print("Live resources: CPU \(resources.reading.cpu!), GPU \(resources.reading.gpu!), Memory \(resources.reading.memoryFraction!), readable app memory groups \(resources.reading.apps.count)")
            for dark in [false, true] {
                let view = NSHostingView(rootView: DetailPanel(appState: state, updateChecker: checker, resourceMonitor: resources)
                    .environment(\.colorScheme, dark ? .dark : .light))
                view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let size = view.fittingSize
                assert(size.width == 320 && size.height < 700)
                view.frame = NSRect(origin: .zero, size: size)
                view.layoutSubtreeIfNeeded()
                let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("live-\(dark ? "dark" : "light").png"))
                print("Rendered live app list: \(size)")
            }
            let stoppedCPU = resources.reading.cpu
            let stoppedMemory = resources.reading.memoryUsed
            let stoppedApps = resources.reading.apps
            RunLoop.main.run(until: Date().addingTimeInterval(5.2))
            assert(resources.reading.cpu == stoppedCPU && resources.reading.memoryUsed == stoppedMemory)
            assert(resources.reading.apps == stoppedApps)
            resources.start()
            resources.start() // Idempotent start must not create another sampling loop.
            assert(resources.reading.cpu == nil && resources.apps.isEmpty)
            resources.stop()
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            assert(resources.reading.cpu == nil && resources.apps.isEmpty)
            print("Resource stop, restart and cancellation checks passed.")
            let samples = state.history
            assert(samples.count >= 2, "Live polling must deliver multiple samples")
            let interval = samples.last!.timestamp.timeIntervalSince(samples[samples.count - 2].timestamp)
            assert(interval >= 4 && interval <= 7, "Expected the original five-second polling interval")
            print("Live IOKit polling: \(samples.count) samples, last interval \(interval)s")
        }
        print("UI smoke checks passed: 20 charge/connection cases, 1x/2x templates, light/dark compact panels.")
    }
}
