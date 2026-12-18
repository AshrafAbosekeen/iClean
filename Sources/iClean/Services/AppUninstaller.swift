import Foundation

public final class AppUninstaller: Sendable {
    private let homeURL: URL

    public init(homeURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeURL = homeURL
    }

    public func scanInstalledApps(limit: Int = 60) -> [InstalledAppItem] {
        let fm = FileManager.default
        let appDirs = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            homeURL.appendingPathComponent("Applications", isDirectory: true)
        ]

        var apps: [InstalledAppItem] = []

        for dir in appDirs {
            guard let contents = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                continue
            }
            for appURL in contents where appURL.pathExtension == "app" {
                let name = appURL.deletingPathExtension().lastPathComponent
                if name.lowercased() == "iclean" { continue }

                let bundleID = Bundle(url: appURL)?.bundleIdentifier
                let appSize = directorySize(at: appURL)
                let leftovers = findLeftovers(appName: name, bundleID: bundleID)
                let leftoverSize = leftovers.reduce(0) { $0 + directorySize(at: $1) }

                apps.append(
                    InstalledAppItem(
                        name: name,
                        bundleIdentifier: bundleID,
                        appURL: appURL,
                        appSizeBytes: appSize,
                        leftoverURLs: leftovers,
                        leftoverSizeBytes: leftoverSize
                    )
                )
            }
        }

        return Array(apps.sorted { $0.totalSizeBytes > $1.totalSizeBytes }.prefix(limit))
    }

    public func uninstallAppToTrash(_ item: InstalledAppItem) throws {
        let fm = FileManager.default
        try fm.trashItem(at: item.appURL, resultingItemURL: nil)
        for url in item.leftoverURLs where fm.fileExists(atPath: url.path) {
            try? fm.trashItem(at: url, resultingItemURL: nil)
        }
    }

    private func findLeftovers(appName: String, bundleID: String?) -> [URL] {
        let fm = FileManager.default
        let searchRoots = [
            homeURL.appendingPathComponent("Library/Application Support", isDirectory: true),
            homeURL.appendingPathComponent("Library/Caches", isDirectory: true),
            homeURL.appendingPathComponent("Library/Logs", isDirectory: true),
            homeURL.appendingPathComponent("Library/Saved Application State", isDirectory: true)
        ]

        var matches: [URL] = []
        let loweredName = appName.lowercased()
        let loweredBundle = bundleID?.lowercased()

        for root in searchRoots {
            guard let children = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
                continue
            }
            for child in children {
                let item = child.lastPathComponent.lowercased()
                if item == loweredName || (loweredBundle != nil && item.contains(loweredBundle!)) {
                    matches.append(child)
                }
            }
        }

        if let bundleID {
            let plist = homeURL.appendingPathComponent("Library/Preferences/\(bundleID).plist")
            if fm.fileExists(atPath: plist.path) {
                matches.append(plist)
            }
        }

        return matches
    }

    private func directorySize(at url: URL) -> UInt64 {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let vals = try? url.resourceValues(forKeys: Set(keys)) else { return 0 }
        if vals.isRegularFile == true {
            return UInt64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
        }
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in true }
        ) else { return 0 }

        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            guard let fVals = try? fileURL.resourceValues(forKeys: Set(keys)),
                  fVals.isSymbolicLink != true,
                  fVals.isRegularFile == true
            else { continue }
            total += UInt64(fVals.totalFileAllocatedSize ?? fVals.fileSize ?? 0)
        }
        return total
    }
}
