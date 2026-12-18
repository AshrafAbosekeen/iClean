import Darwin
import Foundation

public final class MemoryMonitor: Sendable {
    public init() {}

    public func sample() -> MemoryMetrics {
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        var pageSize: vm_size_t = 4096
        host_page_size(mach_host_self(), &pageSize)
        let pageBytes = UInt64(pageSize)

        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        var activeBytes: UInt64 = 0
        var wiredBytes: UInt64 = 0
        var compressedBytes: UInt64 = 0
        var freeBytes: UInt64 = 0

        if kr == KERN_SUCCESS {
            activeBytes = UInt64(vmStats.active_count) * pageBytes
            wiredBytes = UInt64(vmStats.wire_count) * pageBytes
            compressedBytes = UInt64(vmStats.compressor_page_count) * pageBytes
            freeBytes = (UInt64(vmStats.free_count) + UInt64(vmStats.inactive_count)) * pageBytes
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.stride
        sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0)

        let swapTotal = UInt64(swap.xsu_total)
        let swapUsed = UInt64(swap.xsu_used)

        let usedRatio = totalBytes > 0 ? Double(activeBytes + wiredBytes + compressedBytes) / Double(totalBytes) : 0
        let pressure: MemoryPressureLevel
        if usedRatio >= 0.90 || swapUsed > 2 * 1024 * 1024 * 1024 {
            pressure = .critical
        } else if usedRatio >= 0.78 || swapUsed > 768 * 1024 * 1024 {
            pressure = .warning
        } else {
            pressure = .normal
        }

        return MemoryMetrics(
            totalBytes: totalBytes,
            activeBytes: activeBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            freeBytes: freeBytes,
            swapTotalBytes: swapTotal,
            swapUsedBytes: swapUsed,
            pressureLevel: pressure
        )
    }
}
