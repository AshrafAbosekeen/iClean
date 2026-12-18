import Foundation

public final class DiskMonitor: Sendable {
    public init() {}

    public func sample() -> DiskMetrics {
        let rootURL = URL(fileURLWithPath: NSHomeDirectory())
        do {
            let values = try rootURL.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .volumeAvailableCapacityKey
            ])
            let total = UInt64(max(0, values.volumeTotalCapacity ?? 0))
            let importantAvail = values.volumeAvailableCapacityForImportantUsage ?? 0
            let basicAvail = Int64(values.volumeAvailableCapacity ?? 0)
            let avail = UInt64(max(0, max(importantAvail, basicAvail)))
            return DiskMetrics(totalBytes: total, availableBytes: avail)
        } catch {
            return .zero
        }
    }
}
