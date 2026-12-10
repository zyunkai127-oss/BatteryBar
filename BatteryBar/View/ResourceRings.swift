import SwiftUI

struct ResourceRings: View {
    let reading: ResourceReading

    var body: some View {
        HStack(spacing: 14) {
            ring("CPU", icon: "cpu", fraction: reading.cpu)
                .help("Overall CPU utilization, normalized across all cores")
            ring("GPU", icon: "square.3.layers.3d", fraction: reading.gpu)
                .help("GPU busy percentage reported by the graphics driver")
            ring("Memory", icon: "memorychip", fraction: reading.memoryFraction)
                .help(reading.memoryUsed.map {
                    String(format: "%.1f / %.1f GB used; excludes reclaimable file cache. High usage alone does not mean memory pressure.", $0 / 1e9, reading.memoryTotal / 1e9)
                } ?? "Memory measurement unavailable")
        }
        .padding(.vertical, 4)
    }

    private func ring(_ title: String, icon: String, fraction: Double?) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(.primary.opacity(0.1), lineWidth: 5)
                if let fraction {
                    Circle()
                        .trim(from: 0, to: min(1, max(0, fraction)))
                        .stroke(.green, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 64, height: 64)
            Text(fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(fraction.map { "\(Int(($0 * 100).rounded())) percent" } ?? "Unavailable or sampling")
    }
}
