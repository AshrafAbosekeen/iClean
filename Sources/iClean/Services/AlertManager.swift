import Foundation
import ServiceManagement
import UserNotifications

@MainActor
public final class AppSettings {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var cpuAlertThreshold: Double {
        get {
            let val = defaults.double(forKey: "cpuAlertThreshold")
            return val > 0 ? val : 85.0
        }
        set { defaults.set(newValue, forKey: "cpuAlertThreshold") }
    }

    public var diskLowThresholdGB: Double {
        get {
            let val = defaults.double(forKey: "diskLowThresholdGB")
            return val > 0 ? val : 25.0
        }
        set { defaults.set(newValue, forKey: "diskLowThresholdGB") }
    }

    public var notificationsEnabled: Bool {
        get {
            if defaults.object(forKey: "notificationsEnabled") == nil { return true }
            return defaults.bool(forKey: "notificationsEnabled")
        }
        set { defaults.set(newValue, forKey: "notificationsEnabled") }
    }

    public var autoCleanEnabled: Bool {
        get {
            if defaults.object(forKey: "autoCleanEnabled") == nil { return true }
            return defaults.bool(forKey: "autoCleanEnabled")
        }
        set { defaults.set(newValue, forKey: "autoCleanEnabled") }
    }

    public var lastAutoCleanDate: Date? {
        get { defaults.object(forKey: "lastAutoCleanDate") as? Date }
        set { defaults.set(newValue, forKey: "lastAutoCleanDate") }
    }

    public var autoCleanCategories: Set<CleanableCategoryKind> {
        get {
            guard let raw = defaults.stringArray(forKey: "autoCleanCategories") else {
                return [.trash, .userLogs, .devPackageCaches]
            }
            return Set(raw.compactMap { CleanableCategoryKind(rawValue: $0) })
        }
        set {
            defaults.set(newValue.map(\.rawValue), forKey: "autoCleanCategories")
        }
    }

    public var protectedProcessNames: Set<String> {
        get {
            guard let raw = defaults.stringArray(forKey: "protectedProcessNames") else {
                return Self.defaultProtectedNames
            }
            return Set(raw.map { $0.lowercased() })
        }
        set {
            defaults.set(Array(newValue).sorted(), forKey: "protectedProcessNames")
        }
    }

    public static let defaultProtectedNames: Set<String> = [
        "finder", "dock", "windowserver", "loginwindow", "systemuiserver",
        "controlcenter", "notificationcenter", "spotlight", "mds", "mds_stores",
        "iclean", "terminal", "iterm2", "antigravity", "xcode", "coreservicesd"
    ]

    public var isLaunchAtLoginEnabled: Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    public func setLaunchAtLogin(_ enabled: Bool) throws {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}

@MainActor
public final class AlertManager {
    private var lastAlertDates: [String: Date] = [:]
    private let cooldownSeconds: TimeInterval = 300
    private var sustainedHighCPUCount = 0

    public init() {}

    public func requestNotificationPermissionIfNeeded() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        Task.detached {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
    }

    public func evaluate(
        cpu: CPUMetrics,
        memory: MemoryMetrics,
        disk: DiskMetrics,
        thermal: ThermalBatteryMetrics,
        topCPUProcess: ProcessItem?,
        settings: AppSettings
    ) -> [AlertItem] {
        var alerts: [AlertItem] = []

        if cpu.totalUsedPercent >= settings.cpuAlertThreshold {
            sustainedHighCPUCount += 1
            if sustainedHighCPUCount >= 3 {
                let procHint = topCPUProcess.map { " Top: \($0.name) (\(Int($0.cpuPercent))%)." } ?? ""
                alerts.append(
                    AlertItem(
                        timestamp: Date(),
                        title: "Sustained High CPU",
                        message: "CPU usage has been at \(Int(cpu.totalUsedPercent))%.\(procHint)",
                        severity: .strained
                    )
                )
                sendNotificationIfAllowed(
                    key: "high_cpu",
                    title: "iClean: High CPU Usage",
                    body: "CPU is at \(Int(cpu.totalUsedPercent))%.\(procHint)",
                    enabled: settings.notificationsEnabled
                )
            }
        } else {
            sustainedHighCPUCount = 0
        }

        if memory.pressureLevel == .critical {
            alerts.append(
                AlertItem(
                    timestamp: Date(),
                    title: "Critical Memory Pressure",
                    message: "RAM is \(Int(memory.usedPercent))% full with \(ByteFormatter.string(from: memory.swapUsedBytes)) swap used.",
                    severity: .strained
                )
            )
            sendNotificationIfAllowed(
                key: "high_mem",
                title: "iClean: Memory Pressure Critical",
                body: "RAM is \(Int(memory.usedPercent))% full. Consider closing heavy tabs or apps.",
                enabled: settings.notificationsEnabled
            )
        }

        let freeGB = Double(disk.availableBytes) / 1_073_741_824.0
        if disk.totalBytes > 0 && freeGB < settings.diskLowThresholdGB {
            alerts.append(
                AlertItem(
                    timestamp: Date(),
                    title: "Low Disk Space",
                    message: String(format: "Only %.1f GB free (%.0f%% used).", freeGB, disk.usedPercent),
                    severity: freeGB < 10 ? .strained : .moderate
                )
            )
            sendNotificationIfAllowed(
                key: "low_disk",
                title: "iClean: Low Disk Space",
                body: String(format: "Only %.1f GB remaining. Run Safe Clean to reclaim space.", freeGB),
                enabled: settings.notificationsEnabled
            )
        }

        if thermal.thermalState == .serious || thermal.thermalState == .critical {
            alerts.append(
                AlertItem(
                    timestamp: Date(),
                    title: "Thermal Throttling Risk",
                    message: "Mac thermal state is \(thermal.thermalLabel).",
                    severity: .strained
                )
            )
            sendNotificationIfAllowed(
                key: "thermal",
                title: "iClean: Mac Running Hot",
                body: "Thermal state is \(thermal.thermalLabel). Performance may throttle.",
                enabled: settings.notificationsEnabled
            )
        }

        return alerts
    }

    private func sendNotificationIfAllowed(key: String, title: String, body: String, enabled: Bool) {
        guard enabled, Bundle.main.bundleURL.pathExtension == "app" else { return }
        let now = Date()
        if let last = lastAlertDates[key], now.timeIntervalSince(last) < cooldownSeconds {
            return
        }
        lastAlertDates[key] = now

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "\(key)-\(Int(now.timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
