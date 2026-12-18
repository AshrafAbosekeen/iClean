import Foundation
import Testing
@testable import iClean

@Suite("iClean Core Tests")
struct iCleanTests {
    @Test("CPU, Memory, Disk, and Thermal monitors return valid samples")
    func systemMonitorsSample() {
        let cpu = CPUMonitor().sample()
        #expect(cpu.logicalCoreCount >= 1)

        let mem = MemoryMonitor().sample()
        #expect(mem.totalBytes > 0)
        #expect(mem.usedPercent >= 0 && mem.usedPercent <= 100)

        let disk = DiskMonitor().sample()
        #expect(disk.totalBytes > 0)

        let thermal = ThermalBatteryMonitor().sample()
        #expect(!thermal.thermalLabel.isEmpty)
    }

    @Test("SafeCleaner scans and cleans temporary home directory safely")
    func safeCleanerInTempHome() throws {
        let fm = FileManager.default
        let tempHome = fm.temporaryDirectory.appendingPathComponent("iclean-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempHome) }

        let trashDir = tempHome.appendingPathComponent(".Trash", isDirectory: true)
        let logsDir = tempHome.appendingPathComponent("Library/Logs", isDirectory: true)
        try fm.createDirectory(at: trashDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: logsDir, withIntermediateDirectories: true)

        let trashFile = trashDir.appendingPathComponent("old.tmp")
        let logFile = logsDir.appendingPathComponent("app.log")
        try Data(repeating: 0x41, count: 4096).write(to: trashFile)
        try Data(repeating: 0x42, count: 2048).write(to: logFile)

        let cleaner = SafeCleaner(homeURL: tempHome)
        let scan = cleaner.scan(categories: [.trash, .userLogs])
        let trashSummary = scan.first { $0.kind == .trash }
        let logSummary = scan.first { $0.kind == .userLogs }

        #expect((trashSummary?.itemCount ?? 0) == 1)
        #expect((logSummary?.itemCount ?? 0) == 1)

        let result = cleaner.clean(categories: [.trash])
        #expect(result.removedItems == 1)
        #expect(!fm.fileExists(atPath: trashFile.path))
        #expect(fm.fileExists(atPath: logFile.path))
    }

    @MainActor
    @Test("AlertManager triggers low disk alert below threshold")
    func alertManagerLowDisk() {
        let suiteName = "iclean.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.notificationsEnabled = false
        settings.diskLowThresholdGB = 50.0

        let manager = AlertManager()
        let disk = DiskMetrics(totalBytes: 500 * 1_073_741_824, availableBytes: 10 * 1_073_741_824)

        let alerts = manager.evaluate(
            cpu: .zero,
            memory: .zero,
            disk: disk,
            thermal: .zero,
            topCPUProcess: nil,
            settings: settings
        )

        #expect(alerts.contains { $0.title == "Low Disk Space" })
    }

    @Test("LargeFileScanner finds files above threshold in temp home")
    func largeFileScannerTempHome() throws {
        let fm = FileManager.default
        let tempHome = fm.temporaryDirectory.appendingPathComponent("iclean-large-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempHome) }

        let downloads = tempHome.appendingPathComponent("Downloads", isDirectory: true)
        try fm.createDirectory(at: downloads, withIntermediateDirectories: true)

        let bigFile = downloads.appendingPathComponent("big.bin")
        let smallFile = downloads.appendingPathComponent("small.txt")
        try Data(repeating: 0x01, count: 2 * 1_048_576).write(to: bigFile)
        try Data(repeating: 0x02, count: 1024).write(to: smallFile)

        let scanner = LargeFileScanner(homeURL: tempHome)
        let found = scanner.scan(minSizeMB: 1)
        #expect(found.count == 1)
        #expect(found.first?.name == "big.bin")
    }
}
