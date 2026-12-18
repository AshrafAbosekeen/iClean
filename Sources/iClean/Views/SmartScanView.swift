import SwiftUI

struct SmartScanView: View {
    @Bindable var store: SystemMonitorStore
    var onNavigate: (DashboardTab) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroCard
                storageBreakdownCard
                insightsCard
            }
            .padding(24)
        }
    }

    private var heroCard: some View {
        HStack(spacing: 24) {
            ZStack {
                Circle()
                    .stroke(.quaternary, lineWidth: 14)
                Circle()
                    .trim(from: 0, to: CGFloat(store.healthScore) / 100.0)
                    .stroke(
                        AngularGradient(
                            colors: [scoreColor.opacity(0.7), scoreColor],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.6), value: store.healthScore)

                VStack(spacing: 2) {
                    Text("\(store.healthScore)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("HEALTH")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 118, height: 118)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Mac Health: \(store.overallHealth.rawValue)")
                        .font(.title2.bold())
                    Text("·")
                        .foregroundStyle(.secondary)
                    Text("\(ByteFormatter.string(from: store.totalCleanableBytes)) cleanable")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                Text("One-click scan checks regenerable caches, memory pressure, CPU spikes, and storage health.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Button {
                        store.refreshNow()
                        store.scanCleanableSpace()
                        store.quickCleanSafeDefaults()
                    } label: {
                        Label(
                            store.isCleaning ? "Optimizing..." : "Smart Optimize",
                            systemImage: "sparkles"
                        )
                        .padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(store.isCleaning)

                    Button {
                        store.refreshNow()
                        store.scanCleanableSpace()
                        store.scanLargeFiles()
                    } label: {
                        Label(store.isScanning ? "Scanning..." : "Rescan All", systemImage: "arrow.clockwise")
                    }
                    .controlSize(.large)
                    .disabled(store.isScanning)
                }

                if let msg = store.lastCleanMessage {
                    Text(msg)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                }
            }
            Spacer()
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(scoreColor.opacity(0.25), lineWidth: 1)
                )
        )
    }

    private var storageBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SSD Storage Breakdown")
                    .font(.headline)
                Spacer()
                Text("\(ByteFormatter.string(from: store.disk.availableBytes)) free of \(ByteFormatter.string(from: store.disk.totalBytes))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                HStack(spacing: 2) {
                    let total = max(1, store.disk.totalBytes)
                    ForEach(store.storageSegments) { seg in
                        let fraction = CGFloat(seg.bytes) / CGFloat(total)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(segmentColor(seg.colorName))
                            .frame(width: max(4, geo.size.width * fraction))
                    }
                }
            }
            .frame(height: 16)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], alignment: .leading, spacing: 6) {
                ForEach(store.storageSegments) { seg in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(segmentColor(seg.colorName))
                            .frame(width: 8, height: 8)
                        Text(seg.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(ByteFormatter.string(from: seg.bytes))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 14))
    }

    private var insightsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Smart Insights & Recommendations")
                .font(.headline)

            ForEach(store.smartInsights) { insight in
                HStack(spacing: 12) {
                    Image(systemName: insightIcon(insight.severity))
                        .font(.title3)
                        .foregroundStyle(insightColor(insight.severity))
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(insight.title)
                            .font(.subheadline.weight(.semibold))
                        Text(insight.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if let action = insight.actionLabel {
                        Button(action) {
                            if action == "Clean Safe Junk" {
                                onNavigate(.cleaner)
                            } else if action == "Find Large Files" {
                                onNavigate(.largeFiles)
                            }
                        }
                        .controlSize(.small)
                    }
                }
                .padding(12)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var scoreColor: Color {
        if store.healthScore >= 80 { return .green }
        if store.healthScore >= 55 { return .orange }
        return .red
    }

    private func segmentColor(_ name: String) -> Color {
        switch name {
        case "blue": return .blue
        case "purple": return .purple
        case "orange": return .orange
        case "red": return .red
        case "green": return .green
        default: return .secondary.opacity(0.45)
        }
    }

    private func insightIcon(_ severity: HealthStatus) -> String {
        switch severity {
        case .optimal: return "checkmark.seal.fill"
        case .moderate: return "exclamationmark.triangle.fill"
        case .strained: return "flame.fill"
        }
    }

    private func insightColor(_ severity: HealthStatus) -> Color {
        switch severity {
        case .optimal: return .green
        case .moderate: return .orange
        case .strained: return .red
        }
    }
}
