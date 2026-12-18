import AppKit
import Foundation
import Observation

@MainActor
@Observable
public final class SystemMonitorStore {
    public private(set) var cpu: CPUMetrics = .zero
    public private(set) var memory: MemoryMetrics = .zero
    public private(set) var disk: DiskMetrics = .zero
    public private(set) var thermal: ThermalBatteryMetrics = .zero
    public private(set) var topCPUProcesses: [ProcessItem] = []
    public private(set) var topMemoryProcesses: [ProcessItem] = []
    public private(set) var history: [MetricSample] = []
    public private(set) var cleanableItems: [CleanableItemSummary] = []
    public private(set) var largeFiles: [LargeFileItem] = []
    public private(set) var loginAgents: [LoginAgentItem] = []
    public private(set) var installedApps: [InstalledAppItem] = []
    public private(set) var activeAlerts: [AlertItem] = []

    public private(set) var lastCleanMessage: String?
    public private(set) var isScanning = false
    public private(set) var isCleaning = false
    public private(set) var isScanningLargeFiles = false
    public private(set) var isScanningApps = false

    public let settings: AppSettings

    private let cpuMonitor = CPUMonitor()
    private let memoryMonitor = MemoryMonitor()
    private let diskMonitor = DiskMonitor()
    private let thermalMonitor = ThermalBatteryMonitor()
    private let processMonitor = ProcessMonitor()
    private let cleaner = SafeCleaner()
    private let largeFileScanner = LargeFileScanner()
    private let loginItemsScanner = LoginItemsScanner()
    private let appUninstaller = AppUninstaller()
    private let alertManager = AlertManager()

    private var timerTask: Task<Void, Never>?

    public var overallHealth: HealthStatus {
        if activeAlerts.contains(where: { $0.severity == .strained }) {
            return .strained
        }
        if !activeAlerts.isEmpty || cpu.totalUsedPercent > 70 || memory.pressureLevel == .warning {
            return .moderate
        }
        return .optimal
    }

    public var healthScore: Int {
        var score = 100.0
        if cpu.totalUsedPercent > 40 {
            score -= min(25, (cpu.totalUsedPercent - 40) * 0.45)
        }
        if memory.pressureLevel == .warning { score -= 12 }
        if memory.pressureLevel == .critical { score -= 25 }
        if disk.usedPercent > 80 {
            score -= min(25, (disk.usedPercent - 80) * 1.4)
        }
        if thermal.thermalState == .fair { score -= 5 }
        if thermal.thermalState == .serious { score -= 15 }
        if thermal.thermalState == .critical { score -= 25 }

        let cleanableGB = Double(totalCleanableBytes) / 1_073_741_824.0
        if cleanableGB > 1.0 {
            score -= min(10, cleanableGB * 1.5)
        }
        return max(10, min(100, Int(score.rounded())))
    }

    public var totalCleanableBytes: UInt64 {
        cleanableItems.reduce(0) { $0 + $1.sizeBytes }
    }

    public var smartInsights: [SmartInsight] {
        var insights: [SmartInsight] = []

        if totalCleanableBytes > 100 * 1_048_576 {
            insights.append(
                SmartInsight(
                    title: "\(ByteFormatter.string(from: totalCleanableBytes)) of Safe Junk Found",
                    detail: "Regenerable logs, Trash, and developer caches can be cleaned without affecting your apps.",
                    severity: disk.usedPercent > 85 ? .moderate : .optimal,
                    actionLabel: "Clean Safe Junk"
                )
            )
        }

        if let topMem = topMemoryProcesses.first, topMem.memoryBytes > 500 * 1_048_576 {
            insights.append(
                SmartInsight(
                    title: "\(topMem.name) is using \(ByteFormatter.string(from: topMem.memoryBytes)) RAM",
                    detail: memory.pressureLevel == .normal
                        ? "Memory pressure is normal, so no action is required right now."
                        : "Closing unused tabs or restarting this app will reduce swap usage.",
                    severity: memory.pressureLevel == .critical ? .strained : .optimal,
                    actionLabel: nil
                )
            )
        }

        if let topCPU = topCPUProcesses.first, topCPU.cpuPercent > 65 {
            insights.append(
                SmartInsight(
                    title: "\(topCPU.name) is using \(Int(topCPU.cpuPercent))% CPU",
                    detail: "Sustained high CPU increases fan noise and battery drain.",
                    severity: .moderate,
                    actionLabel: nil
                )
            )
        }

        if disk.totalBytes > 0 && disk.usedPercent >= 85 {
            let freeText = ByteFormatter.string(from: disk.availableBytes)
            insights.append(
                SmartInsight(
                    title: "SSD is \(Int(disk.usedPercent))% Full (\(freeText) free)",
                    detail: "Keeping at least 15–20% free helps macOS maintain fast APFS and swap performance.",
                    severity: disk.usedPercent >= 92 ? .strained : .moderate,
                    actionLabel: "Find Large Files"
                )
            )
        }

        if insights.isEmpty {
            insights.append(
                SmartInsight(
                    title: "Your Mac is Running Smoothly",
                    detail: "CPU, memory pressure, and thermals are all in an optimal state.",
                    severity: .optimal,
                    actionLabel: nil
                )
            )
        }

        return insights
    }

    public var storageSegments: [StorageSegment] {
        let trashBytes = cleanableItems.first(where: { $0.kind == .trash })?.sizeBytes ?? 0
        let devBytes = (cleanableItems.first(where: { $0.kind == .xcodeDerivedData })?.sizeBytes ?? 0)
            + (cleanableItems.first(where: { $0.kind == .devPackageCaches })?.sizeBytes ?? 0)
        let cacheLogBytes = (cleanableItems.first(where: { $0.kind == .userCaches })?.sizeBytes ?? 0)
            + (cleanableItems.first(where: { $0.kind == .userLogs })?.sizeBytes ?? 0)
        let knownAppsBytes = installedApps.reduce(0) { $0 + $1.appSizeBytes }

        let accountedUsed = trashBytes + devBytes + cacheLogBytes + knownAppsBytes
        let otherUsed = disk.usedBytes > accountedUsed ? (disk.usedBytes - accountedUsed) : 0

        return [
            StorageSegment(label: "Apps", bytes: knownAppsBytes, colorName: "blue"),
            StorageSegment(label: "Dev Caches", bytes: devBytes, colorName: "purple"),
            StorageSegment(label: "Caches & Logs", bytes: cacheLogBytes, colorName: "orange"),
            StorageSegment(label: "Trash", bytes: trashBytes, colorName: "red"),
            StorageSegment(label: "System & Files", bytes: otherUsed, colorName: "gray"),
            StorageSegment(label: "Free", bytes: disk.availableBytes, colorName: "green")
        ].filter { $0.bytes > 0 }
    }

    public init(settings: AppSettings = AppSettings()) {
        self.settings = settings
        alertManager.requestNotificationPermissionIfNeeded()
        refreshNow()
        scanCleanableSpace()
        scanLoginAgents()
        startPolling()
    }

    public func startPolling() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { break }
                self?.refreshNow()
            }
        }
    }

    public func refreshNow() {
        cpu = cpuMonitor.sample()
        memory = memoryMonitor.sample()
        disk = diskMonitor.sample()
        thermal = thermalMonitor.sample()

        let procs = processMonitor.sampleTopProcesses(
            protectedNames: settings.protectedProcessNames,
            limit: 25
        )
        topCPUProcesses = procs.topCPU
        topMemoryProcesses = procs.topMemory

        history.append(
            MetricSample(
                timestamp: Date(),
                cpuPercent: cpu.totalUsedPercent,
                memoryPercent: memory.usedPercent
            )
        )
        if history.count > 60 {
            history.removeFirst(history.count - 60)
        }

        activeAlerts = alertManager.evaluate(
            cpu: cpu,
            memory: memory,
            disk: disk,
            thermal: thermal,
            topCPUProcess: topCPUProcesses.first,
            settings: settings
        )

        maybeRunScheduledAutoClean()
    }

    public func scanCleanableSpace() {
        guard !isScanning else { return }
        isScanning = true
        let cleanerRef = cleaner
        Task.detached(priority: .utility) {
            let results = cleanerRef.scan()
            await MainActor.run { [weak self] in
                self?.cleanableItems = results
                self?.isScanning = false
            }
        }
    }

    public func scanLargeFiles(minSizeMB: Int = 100) {
        guard !isScanningLargeFiles else { return }
        isScanningLargeFiles = true
        let scannerRef = largeFileScanner
        Task.detached(priority: .utility) {
            let results = scannerRef.scan(minSizeMB: minSizeMB)
            await MainActor.run { [weak self] in
                self?.largeFiles = results
                self?.isScanningLargeFiles = false
            }
        }
    }

    public func trashLargeFile(_ item: LargeFileItem) {
        do {
            try largeFileScanner.moveToTrash(item.url)
            largeFiles.removeAll { $0.id == item.id }
            disk = diskMonitor.sample()
            scanCleanableSpace()
        } catch {
            lastCleanMessage = "Could not trash \(item.name): \(error.localizedDescription)"
        }
    }

    public func scanLoginAgents() {
        let scannerRef = loginItemsScanner
        Task.detached(priority: .utility) {
            let agents = scannerRef.scan()
            await MainActor.run { [weak self] in
                self?.loginAgents = agents
            }
        }
    }

    public func removeLoginAgent(_ item: LoginAgentItem) {
        do {
            try loginItemsScanner.removeUserAgent(item)
            loginAgents.removeAll { $0.id == item.id }
        } catch {
            lastCleanMessage = "Could not remove \(item.label): \(error.localizedDescription)"
        }
    }

    public func scanInstalledApps() {
        guard !isScanningApps else { return }
        isScanningApps = true
        let uninstallerRef = appUninstaller
        Task.detached(priority: .utility) {
            let apps = uninstallerRef.scanInstalledApps()
            await MainActor.run { [weak self] in
                self?.installedApps = apps
                self?.isScanningApps = false
            }
        }
    }

    public func uninstallApp(_ item: InstalledAppItem) {
        do {
            try appUninstaller.uninstallAppToTrash(item)
            installedApps.removeAll { $0.id == item.id }
            disk = diskMonitor.sample()
            lastCleanMessage = "Moved \(item.name) and \(item.leftoverURLs.count) leftover items to Trash"
        } catch {
            lastCleanMessage = "Could not uninstall \(item.name): \(error.localizedDescription)"
        }
    }

    public func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func cleanCategories(_ categories: [CleanableCategoryKind]) {
        guard !isCleaning, !categories.isEmpty else { return }
        isCleaning = true
        let cleanerRef = cleaner
        Task.detached(priority: .userInitiated) {
            let result = cleanerRef.clean(categories: categories)
            let updatedScan = cleanerRef.scan()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.cleanableItems = updatedScan
                self.disk = self.diskMonitor.sample()
                self.isCleaning = false
                let freedText = ByteFormatter.string(from: result.freedBytes)
                self.lastCleanMessage = "Freed \(freedText) (\(result.removedItems) items)"
            }
        }
    }

    public func quickCleanSafeDefaults() {
        let safeDefaults = Array(settings.autoCleanCategories.filter(\.isSafeForAutoClean))
        cleanCategories(safeDefaults.isEmpty ? [.trash, .userLogs, .devPackageCaches] : safeDefaults)
    }

    public func terminateProcess(pid: Int32, force: Bool) {
        _ = processMonitor.terminateProcess(pid: pid, force: force)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            refreshNow()
        }
    }

    private func maybeRunScheduledAutoClean() {
        guard settings.autoCleanEnabled else { return }
        let now = Date()
        let dueBySchedule: Bool
        if let last = settings.lastAutoCleanDate {
            dueBySchedule = now.timeIntervalSince(last) >= 86_400
        } else {
            dueBySchedule = true
        }

        let freeGB = Double(disk.availableBytes) / 1_073_741_824.0
        let dueByLowDisk = disk.totalBytes > 0 && freeGB < settings.diskLowThresholdGB

        guard dueBySchedule || dueByLowDisk else { return }
        settings.lastAutoCleanDate = now
        let safeCategories = Array(settings.autoCleanCategories.filter(\.isSafeForAutoClean))
        if !safeCategories.isEmpty {
            cleanCategories(safeCategories)
        }
    }
}
