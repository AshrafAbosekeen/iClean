import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @Bindable var store: SystemMonitorStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerView

            if let firstAlert = store.activeAlerts.first {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(firstAlert.severity == .strained ? .red : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(firstAlert.title)
                            .font(.caption.bold())
                        Text(firstAlert.message)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                }
                .padding(8)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                MetricMiniCard(
                    title: "CPU",
                    value: "\(Int(store.cpu.totalUsedPercent))%",
                    subtitle: String(format: "Load %.2f", store.cpu.loadAverage1m),
                    symbol: "cpu",
                    tint: store.cpu.totalUsedPercent > 80 ? .red : .blue
                )
                MetricMiniCard(
                    title: "Memory",
                    value: "\(Int(store.memory.usedPercent))%",
                    subtitle: "\(ByteFormatter.string(from: store.memory.swapUsedBytes)) swap",
                    symbol: "memorychip",
                    tint: store.memory.pressureLevel == .critical ? .red : .purple
                )
                MetricMiniCard(
                    title: "Storage",
                    value: "\(Int(store.disk.usedPercent))%",
                    subtitle: "\(ByteFormatter.string(from: store.disk.availableBytes)) free",
                    symbol: "internaldrive",
                    tint: store.disk.usedPercent > 85 ? .orange : .green
                )
                MetricMiniCard(
                    title: "Thermals",
                    value: store.thermal.thermalLabel,
                    subtitle: store.thermal.batteryPercent.map { "Battery \($0)%" } ?? "AC Power",
                    symbol: "thermometer.medium",
                    tint: store.thermal.thermalState == .nominal ? .teal : .orange
                )
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Top Processes")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(store.topCPUProcesses.prefix(3)) { proc in
                    HStack {
                        Text(proc.name)
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Text(String(format: "%.1f%%", proc.cpuPercent))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text(ByteFormatter.string(from: proc.memoryBytes))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }

            if let msg = store.lastCleanMessage {
                Text(msg)
                    .font(.caption2)
                    .foregroundStyle(.green)
            }

            Divider()

            HStack {
                Button {
                    store.quickCleanSafeDefaults()
                } label: {
                    Label(
                        store.isCleaning ? "Cleaning..." : "Safe Clean (\(ByteFormatter.string(from: store.totalCleanableBytes)))",
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.isCleaning)

                Spacer()

                Button("Dashboard") {
                    openWindow(id: "dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .controlSize(.small)

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .controlSize(.small)
                .help("Quit iClean")
            }

            Text("© 2026 Ashraf Abosekeen")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(14)
        .frame(width: 345)
    }

    private var headerView: some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: "bolt.shield.fill")
                    .foregroundStyle(healthColor)
                Text("iClean")
                    .font(.headline)
            }
            Spacer()
            Text("Score \(store.healthScore) · \(store.overallHealth.rawValue)")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(healthColor.opacity(0.15), in: Capsule())
                .foregroundStyle(healthColor)
        }
    }

    private var healthColor: Color {
        switch store.overallHealth {
        case .optimal: return .green
        case .moderate: return .orange
        case .strained: return .red
        }
    }
}

private struct MetricMiniCard: View {
    let title: String
    let value: String
    let subtitle: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title3.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }
}
