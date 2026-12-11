import SwiftUI

struct DetailPanel: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    @ObservedObject var updateChecker: UpdateChecker
    @State private var showDetails = false
    @ObservedObject var resourceMonitor = ResourceMonitor()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let r = appState.smoothedReading {
                batterySummary(r)
                HStack(spacing: 10) {
                    powerCard("Input", icon: "arrow.down.left", watts: r.deliveringWatts, color: .green)
                        .help("Power supplied by the connected charger")
                    powerCard("System", icon: "arrow.up.right", watts: r.consumptionWatts, color: .orange)
                        .help("Power being used by the laptop right now")
                }

                ResourceRings(reading: resourceMonitor.reading)
                appMemoryList

                DisclosureGroup("Battery Details", isExpanded: $showDetails) {
                    verdictLine(r)
                        .padding(.bottom, 4)

                    VStack(spacing: 8) {
                        if r.externalConnected {
                            InfoRow(label: "Adapter", value: r.adapterWatts.map { "\($0)W Charger" } ?? "Connected")
                        }
                        InfoRow(label: "Voltage", value: BatteryFormatters.formatVoltage(r.voltageVolts))
                        InfoRow(label: "Amperage", value: BatteryFormatters.formatAmperage(r.amperageAmps))
                        InfoRow(label: "Temperature", value: BatteryFormatters.formatTemperature(r.temperatureCelsius))
                        InfoRow(label: "Cycles", value: "\(r.cycleCount)")
                        InfoRow(label: "Health", value: BatteryFormatters.formatHealth(r.batteryHealth))
                    }
                    .font(.system(size: 12))
                    .padding(.top, 6)


                }
                .font(.system(size: 12, weight: .medium))

            } else {
                Text("Battery data unavailable")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                Button("About") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/isolson/BatteryBar")!)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)

                Spacer()

                if updateChecker.updateAvailable {
                    Button("Update Available") {
                        if let url = updateChecker.downloadURL {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.blue)

                    Spacer()
                }

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 320)
        .background(colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.97))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var appMemoryList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("TOP PROCESSES")
                Spacer()
                Text("MEMORY")
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            if resourceMonitor.apps.isEmpty {
                Text(resourceMonitor.reading.appMemoryReady ? "App memory unavailable" : "Sampling app memory…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(resourceMonitor.apps) { app in
                    HStack(spacing: 8) {
                        Image(nsImage: app.icon)
                            .resizable()
                            .frame(width: 22, height: 22)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text("\(app.processes) " + (app.processes == 1 ? "process" : "processes"))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(String(format: "%.1f%%", app.fraction * 100))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                            Text(ByteCountFormatter.string(fromByteCount: Int64(app.bytes), countStyle: .memory))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        .monospacedDigit()
                        .fixedSize()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .help("Memory footprint reported by macOS, summed across readable processes in each app. Percentage is relative to total physical RAM, not the sum of the listed apps.")
    }

    // MARK: - Summary

    private func batterySummary(_ r: BatteryReading) -> some View {
        let time = BatteryFormatters.formatTimeRemaining(r.timeRemainingMinutes)
        let showTime = time != "--" && (r.isCharging || !r.externalConnected)
        return HStack(alignment: .center, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: BatteryIcon.symbolName(r.socPercent,
                    externalConnected: r.externalConnected))
                    .font(.system(size: 25))
                    .foregroundStyle(r.externalConnected ? Color.green : Color.primary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(r.socPercent)%")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(r.externalConnected ? "Power Adapter" : "Battery")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Battery \(r.socPercent) percent" +
                (r.externalConnected ? ", power adapter connected" : ", on battery"))
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 5) {
                // ExternalConnected identifies an external supply, not its upstream energy source.
                Text(r.externalConnected ? "External Power" : "On Battery")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .help("External power may come from a charger, dock or power bank.")
                Label(showTime ? time + (r.isCharging ? " to full" : " left") :
                    (r.externalConnected ? "Connected" : "Estimating…"),
                    systemImage: showTime || !r.externalConnected ? "clock" : "powerplug")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .lineLimit(1)
    }

    private func powerCard(_ label: String, icon: String, watts: Double?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(label, systemImage: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(BatteryFormatters.formatWattsNumber(watts, rounded: true))
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("W")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(colorScheme == .dark ? color :
                (label == "Input" ? Color(red: 0.08, green: 0.48, blue: 0.25) :
                    Color(red: 0.72, green: 0.34, blue: 0.02)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.primary.opacity(colorScheme == .dark ? 0.045 : 0.035),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Verdict Line

    @ViewBuilder
    private func verdictLine(_ r: BatteryReading) -> some View {
        let bottleneck = r.chargingBottleneck
        let text = BatteryFormatters.bottleneckText(bottleneck)
        let color = BatteryFormatters.bottleneckColor(bottleneck)
        HStack {
            if !text.isEmpty {
                HStack(spacing: 4) {
                    Circle()
                        .fill(color)
                        .frame(width: 5, height: 5)
                    Text(text)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            } else if !r.externalConnected {
                Text("On Battery")
                    .foregroundStyle(.secondary)
            } else if r.socPercent >= 100 {
                Text("Fully Charged")
                    .foregroundStyle(.secondary)
            }
            Spacer()

        }
        .font(.caption)
    }

}
