import AppKit
import Darwin
import Foundation

public final class ProcessMonitor: @unchecked Sendable {
    private struct PreviousSample {
        let cpuTimeNs: UInt64
        let timestamp: TimeInterval
    }

    private var previousSamples: [Int32: PreviousSample] = [:]
    private let currentUserID = getuid()

    public init() {}

    public func sampleTopProcesses(
        protectedNames: Set<String>,
        limit: Int = 20
    ) -> (topCPU: [ProcessItem], topMemory: [ProcessItem]) {
        let now = Date().timeIntervalSinceReferenceDate
        let pidCountGuess = proc_listallpids(nil, 0)
        guard pidCountGuess > 0 else { return ([], []) }

        var pids = [pid_t](repeating: 0, count: Int(pidCountGuess) + 64)
        let bytesReturned = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard bytesReturned > 0 else { return ([], []) }

        let actualCount = Int(bytesReturned) / MemoryLayout<pid_t>.stride
        let runningApps = Dictionary(
            NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var newSamples: [Int32: PreviousSample] = [:]
        var items: [ProcessItem] = []

        for index in 0..<actualCount {
            let pid = pids[index]
            if pid <= 0 { continue }

            var bsdInfo = proc_bsdinfo()
            let bsdSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
            let bsdRes = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, bsdSize)
            if bsdRes != bsdSize { continue }

            // Only manage processes owned by the current user
            if bsdInfo.pbi_uid != currentUserID { continue }

            var taskInfo = proc_taskinfo()
            let taskSize = Int32(MemoryLayout<proc_taskinfo>.stride)
            let taskRes = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, taskSize)
            if taskRes != taskSize { continue }

            let totalCpuNs = taskInfo.pti_total_user + taskInfo.pti_total_system
            newSamples[pid] = PreviousSample(cpuTimeNs: totalCpuNs, timestamp: now)

            var cpuPct = 0.0
            if let prev = previousSamples[pid] {
                let dt = now - prev.timestamp
                if dt > 0.05, totalCpuNs >= prev.cpuTimeNs {
                    let dCpuSec = Double(totalCpuNs - prev.cpuTimeNs) / 1_000_000_000.0
                    cpuPct = (dCpuSec / dt) * 100.0
                }
            }

            let app = runningApps[pid]
            let procName: String
            if let localized = app?.localizedName, !localized.isEmpty {
                procName = localized
            } else {
                let rawName = withUnsafePointer(to: &bsdInfo.pbi_name) { ptr in
                    ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN)) {
                        String(cString: $0)
                    }
                }
                procName = rawName.isEmpty ? "PID \(pid)" : rawName
            }

            let isProtected = protectedNames.contains(procName.lowercased()) || pid == ProcessInfo.processInfo.processIdentifier

            items.append(
                ProcessItem(
                    pid: pid,
                    name: procName,
                    bundleIdentifier: app?.bundleIdentifier,
                    cpuPercent: cpuPct,
                    memoryBytes: taskInfo.pti_resident_size,
                    isProtected: isProtected
                )
            )
        }

        previousSamples = newSamples

        let topCPU = items.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(limit)
        let topMemory = items.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(limit)
        return (Array(topCPU), Array(topMemory))
    }

    @MainActor
    public func terminateProcess(pid: Int32, force: Bool) -> Bool {
        if pid == ProcessInfo.processInfo.processIdentifier { return false }

        if let app = NSRunningApplication(processIdentifier: pid) {
            if force {
                if app.forceTerminate() { return true }
            } else {
                if app.terminate() { return true }
            }
        }

        let sig = force ? SIGKILL : SIGTERM
        return kill(pid, sig) == 0
    }
}
