import Foundation

public struct LargeFileItem: Identifiable, Sendable {
    public let id = UUID()
    public let url: URL
    public let name: String
    public let sizeBytes: UInt64
    public let modifiedDate: Date?
    public let folderLabel: String
}

public struct LoginAgentItem: Identifiable, Sendable {
    public let id = UUID()
    public let label: String
    public let program: String
    public let plistURL: URL
    public let scope: String
    public let isUserOwned: Bool
}

public struct InstalledAppItem: Identifiable, Sendable {
    public let id = UUID()
    public let name: String
    public let bundleIdentifier: String?
    public let appURL: URL
    public let appSizeBytes: UInt64
    public let leftoverURLs: [URL]
    public let leftoverSizeBytes: UInt64

    public var totalSizeBytes: UInt64 {
        appSizeBytes + leftoverSizeBytes
    }
}

public struct StorageSegment: Identifiable, Sendable {
    public let id = UUID()
    public let label: String
    public let bytes: UInt64
    public let colorName: String
}

public struct SmartInsight: Identifiable, Sendable {
    public let id = UUID()
    public let title: String
    public let detail: String
    public let severity: HealthStatus
    public let actionLabel: String?
}
