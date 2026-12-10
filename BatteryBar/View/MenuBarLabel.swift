import SwiftUI
import AppKit

enum BatteryIcon {
    static func symbolName(_ soc: Int, externalConnected: Bool) -> String {
        if externalConnected { return "battery.100percent.bolt" }
        switch soc {
        case 88...: return "battery.100percent"
        case 63..<88: return "battery.75percent"
        case 38..<63: return "battery.50percent"
        case 13..<38: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

enum MenuBarRenderer {
    static func renderLabel(_ r: BatteryReading) -> NSImage {
        let text = NSAttributedString(string: "\(r.socPercent)%", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.black
        ])
        let icon = NSImage(systemSymbolName: BatteryIcon.symbolName(r.socPercent,
            externalConnected: r.externalConnected), accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 16, weight: .regular))!
        let iconHeight = 22 * icon.size.height / icon.size.width
        let logicalSize = NSSize(width: 26 + ceil(text.size().width), height: 18)
        let image = NSImage(size: logicalSize)

        // Keep both screen representations crisp when moving between displays.
        for scale in [1, 2] {
            guard let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(logicalSize.width) * scale,
                pixelsHigh: Int(logicalSize.height) * scale,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0
            ) else { continue }
            rep.size = logicalSize
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            icon.draw(in: NSRect(x: 0, y: (18 - iconHeight) / 2,
                                 width: 22, height: iconHeight))
            text.draw(at: NSPoint(x: 26, y: (18 - text.size().height) / 2))
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(rep)
        }
        image.isTemplate = true
        image.accessibilityDescription = "Battery \(r.socPercent)%" +
            (r.externalConnected ? ", power adapter connected" : ", on battery")
        return image
    }
}
