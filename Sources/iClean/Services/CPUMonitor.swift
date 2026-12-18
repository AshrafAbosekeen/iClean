import Darwin
import Foundation

public final class CPUMonitor: @unchecked Sendable {
    private var previousTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?

    public init() {}

    public func sample() -> CPUMetrics {
        var cpuCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &cpuInfo,
            &numCpuInfo
        )

        var userTicks: UInt64 = 0
        var sysTicks: UInt64 = 0
        var idleTicks: UInt64 = 0
        var niceTicks: UInt64 = 0

        if result == KERN_SUCCESS, let info = cpuInfo {
            let stride = Int(CPU_STATE_MAX)
            for core in 0..<Int(cpuCount) {
                let offset = core * stride
                userTicks &+= UInt64(UInt32(bitPattern: info[offset + Int(CPU_STATE_USER)]))
                sysTicks &+= UInt64(UInt32(bitPattern: info[offset + Int(CPU_STATE_SYSTEM)]))
                idleTicks &+= UInt64(UInt32(bitPattern: info[offset + Int(CPU_STATE_IDLE)]))
                niceTicks &+= UInt64(UInt32(bitPattern: info[offset + Int(CPU_STATE_NICE)]))
            }
            let size = vm_size_t(numCpuInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var userPct = 0.0
        var sysPct = 0.0
        var idlePct = 100.0

        if let prev = previousTicks {
            let dUser = userTicks &- prev.user
            let dSys = sysTicks &- prev.system
            let dIdle = idleTicks &- prev.idle
            let dNice = niceTicks &- prev.nice
            let total = Double(dUser &+ dSys &+ dIdle &+ dNice)
            if total > 0 {
                userPct = (Double(dUser &+ dNice) / total) * 100.0
                sysPct = (Double(dSys) / total) * 100.0
                idlePct = (Double(dIdle) / total) * 100.0
            }
        }
        previousTicks = (userTicks, sysTicks, idleTicks, niceTicks)

        var loadAvg = [Double](repeating: 0.0, count: 3)
        getloadavg(&loadAvg, 3)

        return CPUMetrics(
            userPercent: userPct,
            systemPercent: sysPct,
            idlePercent: idlePct,
            loadAverage1m: loadAvg[0],
            loadAverage5m: loadAvg[1],
            loadAverage15m: loadAvg[2],
            logicalCoreCount: max(1, Int(cpuCount))
        )
    }
}
