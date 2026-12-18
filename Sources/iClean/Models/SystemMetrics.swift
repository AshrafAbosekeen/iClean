import Foundation

public enum HealthStatus: String, Sendable {
    case optimal = "Optimal"
    case moderate = "Moderate"
    case strained = "Strained"
}

public enum MemoryPressureLevel: String, Sendable {
    case normal = "Normal"
    case warning = "Elevated"
    case critical = "Critical"
}

public struct CPUMetrics: Sendable {
    public let userPercent: Double
    public let systemPercent: Double
    public let idlePercent: Double
    public let loadAverage1m: Double
    public let loadAverage5m: Double
    public let loadAverage15m: Double
    public let logicalCoreCount: Int

    public var totalUsedPercent: Double {
        min(100, max(0, userPercent + systemPercent))
    }

    public static let zero = CPUMetrics(
        userPercent: 0,
        systemPercent: 0,
        idlePercent: 100,
        loadAverage1m: 0,
        loadAverage5m: 0,
        loadAverage15m: 0,
        logicalCoreCount: ProcessInfo.processInfo.processorCount
    )
}

public struct MemoryMetrics: Sendable {
    public let totalBytes: UInt64
    public let activeBytes: UInt64
    public let wiredBytes: UInt64
    public let compressedBytes: UInt64
    public let freeBytes: UInt64
    public let swapTotalBytes: UInt64
    public let swapUsedBytes: UInt64
    public let pressureLevel: MemoryPressureLevel

    public var usedBytes: UInt64 {
        activeBytes + wiredBytes + compressedBytes
    }

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, (Double(usedBytes) / Double(totalBytes)) * 100.0)
    }

    public static let zero = MemoryMetrics(
        totalBytes: ProcessInfo.processInfo.physicalMemory,
        activeBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0,
        freeBytes: ProcessInfo.processInfo.physicalMemory,
        swapTotalBytes: 0,
        swapUsedBytes: 0,
        pressureLevel: .normal
    )
}

public struct DiskMetrics: Sendable {
    public let totalBytes: UInt64
    public let availableBytes: UInt64

    public var usedBytes: UInt64 {
        totalBytes > availableBytes ? (totalBytes - availableBytes) : 0
    }

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, (Double(usedBytes) / Double(totalBytes)) * 100.0)
    }

    public static let zero = DiskMetrics(totalBytes: 0, availableBytes: 0)
}

public struct ThermalBatteryMetrics: Sendable {
    public let thermalState: ProcessInfo.ThermalState
    public let hasBattery: Bool
    public let batteryPercent: Int?
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let timeRemainingMinutes: Int?

    public var thermalLabel: String {
        switch thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Warm"
        case .serious: return "Hot (Throttling Risk)"
        case .critical: return "Critical (Throttling)"
        @unknown default: return "Unknown"
        }
    }

    public static let zero = ThermalBatteryMetrics(
        thermalState: .nominal,
        hasBattery: false,
        batteryPercent: nil,
        isCharging: false,
        isPluggedIn: true,
        timeRemainingMinutes: nil
    )
}

public struct ProcessItem: Identifiable, Sendable {
    public let pid: Int32
    public let name: String
    public let bundleIdentifier: String?
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let isProtected: Bool

    public var id: Int32 { pid }
}

public struct MetricSample: Identifiable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let cpuPercent: Double
    public let memoryPercent: Double
}

public enum CleanableCategoryKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case trash = "Trash"
    case userLogs = "User Logs"
    case userCaches = "App Caches"
    case xcodeDerivedData = "Xcode DerivedData"
    case devPackageCaches = "Dev Package Caches (Homebrew/npm/pip)"

    public var id: String { rawValue }

    public var description: String {
        switch self {
        case .trash:
            return "Files currently sitting in ~/.Trash"
        case .userLogs:
            return "Diagnostic and app logs in ~/Library/Logs"
        case .userCaches:
            return "Regenerable app caches in ~/Library/Caches"
        case .xcodeDerivedData:
            return "Xcode build intermediates in DerivedData"
        case .devPackageCaches:
            return "Downloaded archives in Homebrew, npm, and pip caches"
        }
    }

    public var isSafeForAutoClean: Bool {
        switch self {
        case .trash, .userLogs, .devPackageCaches, .xcodeDerivedData:
            return true
        case .userCaches:
            return false
        }
    }
}

public struct CleanableItemSummary: Identifiable, Sendable {
    public let kind: CleanableCategoryKind
    public let sizeBytes: UInt64
    public let itemCount: Int
    public let paths: [URL]

    public var id: String { kind.id }
}

public struct CleanResult: Sendable {
    public let freedBytes: UInt64
    public let removedItems: Int
    public let errors: [String]
}

public struct AlertItem: Identifiable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let title: String
    public let message: String
    public let severity: HealthStatus
}

public enum ByteFormatter {
    public static func string(from bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB, .useKB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        return formatter.string(fromByteCount: Int64(bytes))
    }
}
