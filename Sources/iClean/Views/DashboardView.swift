import Charts
import SwiftUI

enum DashboardTab: String, CaseIterable, Identifiable {
    case smartScan = "Smart Scan"
    case overview = "Performance"
    case processes = "Processes"
    case cleaner = "Safe Cleaner"
    case largeFiles = "Large Files"
    case appsStartup = "Apps & Startup"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .smartScan: return "bolt.shield.fill"
        case .overview: return "gauge.with.dots.needle.67percent"
        case .processes: return "list.bullet.rectangle"
        case .cleaner: return "sparkles"
        case .largeFiles: return "doc.badge.ellipsis"
        case .appsStartup: return "square.stack.3d.up"
        case .settings: return "gearshape"
        }
    }
}

struct DashboardView: View {
    @Bindable var store: SystemMonitorStore
    @State private var selectedTab: DashboardTab = .smartScan

    var body: some View {
        NavigationSplitView {
            List(DashboardTab.allCases, selection: $selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 185, ideal: 205)
        } detail: {
            switch selectedTab {
            case .smartScan:
                SmartScanView(store: store) { nextTab in
                    selectedTab = nextTab
                }
            case .overview:
                OverviewTabView(store: store)
            case .processes:
                ProcessesTabView(store: store)
            case .cleaner:
                CleanerTabView(store: store)
            case .largeFiles:
                LargeFilesTabView(store: store)
            case .appsStartup:
                AppsAndStartupTabView(store: store)
            case .settings:
                SettingsTabView(store: store)
            }
        }
        .frame(minWidth: 860, minHeight: 580)
    }
}

private struct OverviewTabView: View {
    let store: SystemMonitorStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Live Telemetry · \(store.overallHealth.rawValue)")
                            .font(.title2.bold())
                        Text("Real-time CPU, Memory, Storage, and Thermal sensors")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        store.refreshNow()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    SummaryTile(
                        title: "CPU Usage",
                        primary: String(format: "%.1f%%", store.cpu.totalUsedPercent),
                        detail: String(format: "User %.1f%% · Sys %.1f%% · Load %.2f / %.2f / %.2f", store.cpu.userPercent, store.cpu.systemPercent, store.cpu.loadAverage1m, store.cpu.loadAverage5m, store.cpu.loadAverage15m)
                    )
                    SummaryTile(
                        title: "Memory & Swap",
                        primary: "\(Int(store.memory.usedPercent))% (\(store.memory.pressureLevel.rawValue))",
                        detail: "Used \(ByteFormatter.string(from: store.memory.usedBytes)) · Swap \(ByteFormatter.string(from: store.memory.swapUsedBytes))"
                    )
                    SummaryTile(
                        title: "Disk Storage",
                        primary: "\(ByteFormatter.string(from: store.disk.availableBytes)) Free",
                        detail: "\(ByteFormatter.string(from: store.disk.usedBytes)) of \(ByteFormatter.string(from: store.disk.totalBytes)) used (\(Int(store.disk.usedPercent))%)"
                    )
                    SummaryTile(
                        title: "Thermals & Battery",
                        primary: store.thermal.thermalLabel,
                        detail: store.thermal.batteryPercent.map { "Battery \($0)% · \(store.thermal.isCharging ? "Charging" : (store.thermal.isPluggedIn ? "Plugged In" : "On Battery"))" } ?? "Desktop / AC Power"
                    )
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("CPU & Memory History")
                        .font(.headline)

                    Chart {
                        ForEach(store.history) { sample in
                            LineMark(
                                x: .value("Time", sample.timestamp),
                                y: .value("CPU %", sample.cpuPercent)
                            )
                            .foregroundStyle(by: .value("Metric", "CPU %"))

                            LineMark(
                                x: .value("Time", sample.timestamp),
                                y: .value("Memory %", sample.memoryPercent)
                            )
                            .foregroundStyle(by: .value("Metric", "Memory %"))
                        }
                    }
                    .chartYScale(domain: 0...100)
                    .frame(height: 200)
                }
                .padding()
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(20)
        }
    }
}

private struct SummaryTile: View {
    let title: String
    let primary: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(primary)
                .font(.title3.bold())
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ProcessesTabView: View {
    let store: SystemMonitorStore
    @State private var sortByMemory = false
    @State private var searchText = ""

    private var displayedProcesses: [ProcessItem] {
        let base = sortByMemory ? store.topMemoryProcesses : store.topCPUProcesses
        if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            return base
        }
        return base.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Running User Processes")
                    .font(.title2.bold())
                Spacer()
                TextField("Filter processes...", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 190)
                Picker("Sort", selection: $sortByMemory) {
                    Text("Top CPU").tag(false)
                    Text("Top Memory").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 210)
            }
            .padding([.top, .horizontal], 20)

            Table(displayedProcesses) {
                TableColumn("Process") { proc in
                    HStack(spacing: 6) {
                        Text(proc.name)
                        if proc.isProtected {
                            Text("Protected")
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(.blue.opacity(0.15), in: Capsule())
                        }
                    }
                }
                TableColumn("PID") { proc in
                    Text("\(proc.pid)")
                        .monospacedDigit()
                }
                .width(70)
                TableColumn("CPU %") { proc in
                    Text(String(format: "%.1f%%", proc.cpuPercent))
                        .monospacedDigit()
                }
                .width(80)
                TableColumn("Memory") { proc in
                    Text(ByteFormatter.string(from: proc.memoryBytes))
                        .monospacedDigit()
                }
                .width(95)
                TableColumn("Action") { proc in
                    HStack(spacing: 6) {
                        Button("Quit") {
                            store.terminateProcess(pid: proc.pid, force: false)
                        }
                        .disabled(proc.isProtected)
                        Button("Force") {
                            store.terminateProcess(pid: proc.pid, force: true)
                        }
                        .disabled(proc.isProtected)
                    }
                    .controlSize(.small)
                }
                .width(120)
            }
        }
    }
}

private struct CleanerTabView: View {
    let store: SystemMonitorStore
    @State private var selectedCategories: Set<CleanableCategoryKind> = [.trash, .userLogs, .devPackageCaches]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Safe Disk Cleaner")
                        .font(.title2.bold())
                    Text("Reclaim space from regenerable user caches, logs, and build artifacts")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    store.scanCleanableSpace()
                } label: {
                    Label(store.isScanning ? "Scanning..." : "Rescan", systemImage: "magnifyingglass")
                }
                .disabled(store.isScanning)
            }

            List(store.cleanableItems) { item in
                HStack {
                    Toggle(isOn: Binding(
                        get: { selectedCategories.contains(item.kind) },
                        set: { isOn in
                            if isOn { selectedCategories.insert(item.kind) }
                            else { selectedCategories.remove(item.kind) }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(item.kind.rawValue)
                                    .font(.headline)
                                if item.kind.isSafeForAutoClean {
                                    Text("Auto-Clean Safe")
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(.green.opacity(0.15), in: Capsule())
                                }
                            }
                            Text(item.kind.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(ByteFormatter.string(from: item.sizeBytes))
                            .font(.headline.monospacedDigit())
                        Text("\(item.itemCount) items")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            HStack {
                if let msg = store.lastCleanMessage {
                    Text(msg)
                        .foregroundStyle(.green)
                        .font(.subheadline)
                }
                Spacer()
                Button {
                    store.cleanCategories(Array(selectedCategories))
                } label: {
                    Label(store.isCleaning ? "Cleaning..." : "Clean Selected", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isCleaning || selectedCategories.isEmpty)
            }
        }
        .padding(20)
    }
}

private struct SettingsTabView: View {
    let store: SystemMonitorStore
    @State private var launchAtLogin = false
    @State private var notificationsEnabled = true
    @State private var autoCleanEnabled = true
    @State private var cpuThreshold = 85.0
    @State private var diskThresholdGB = 25.0
    @State private var statusMessage: String?

    var body: some View {
        Form {
            Section("Startup & Notifications") {
                Toggle("Launch iClean at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        do {
                            try store.settings.setLaunchAtLogin(newValue)
                            statusMessage = nil
                        } catch {
                            statusMessage = "Launch at Login requires running from iClean.app: \(error.localizedDescription)"
                        }
                    }

                Toggle("Enable macOS Performance Alerts", isOn: $notificationsEnabled)
                    .onChange(of: notificationsEnabled) { _, newValue in
                        store.settings.notificationsEnabled = newValue
                    }
            }

            Section("Alert Thresholds") {
                Slider(value: $cpuThreshold, in: 50...95, step: 5) {
                    Text("CPU Alert Threshold: \(Int(cpuThreshold))%")
                }
                .onChange(of: cpuThreshold) { _, newValue in
                    store.settings.cpuAlertThreshold = newValue
                }

                Slider(value: $diskThresholdGB, in: 10...80, step: 5) {
                    Text("Low Disk Alert: \(Int(diskThresholdGB)) GB free")
                }
                .onChange(of: diskThresholdGB) { _, newValue in
                    store.settings.diskLowThresholdGB = newValue
                }
            }

            Section("Safe Auto-Clean") {
                Toggle("Automatically clean safe caches daily or on low disk", isOn: $autoCleanEnabled)
                    .onChange(of: autoCleanEnabled) { _, newValue in
                        store.settings.autoCleanEnabled = newValue
                    }
                Text("Auto-clean only touches Trash, User Logs, and Dev Package Caches. Running apps are never terminated automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("About iClean") {
                LabeledContent("Version", value: "1.1.0")
                LabeledContent("Copyright", value: "Copyright © 2026 Ashraf Abosekeen. All rights reserved.")
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .onAppear {
            launchAtLogin = store.settings.isLaunchAtLoginEnabled
            notificationsEnabled = store.settings.notificationsEnabled
            autoCleanEnabled = store.settings.autoCleanEnabled
            cpuThreshold = store.settings.cpuAlertThreshold
            diskThresholdGB = store.settings.diskLowThresholdGB
        }
    }
}
