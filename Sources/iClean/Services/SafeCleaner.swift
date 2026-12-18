import Foundation

public final class SafeCleaner: Sendable {
    private let homeURL: URL
    private let protectedCacheFolderNames: Set<String> = [
        "com.apple.nsurlsessiond",
        "com.apple.bird",
        "CloudKit",
        "GeoServices",
        "com.iclean.app"
    ]

    public init(homeURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeURL = homeURL
    }

    public func candidateURLs(for kind: CleanableCategoryKind) -> [URL] {
        switch kind {
        case .trash:
            return [homeURL.appendingPathComponent(".Trash", isDirectory: true)]
        case .userLogs:
            return [homeURL.appendingPathComponent("Library/Logs", isDirectory: true)]
        case .userCaches:
            return [homeURL.appendingPathComponent("Library/Caches", isDirectory: true)]
        case .xcodeDerivedData:
            return [homeURL.appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true)]
        case .devPackageCaches:
            return [
                homeURL.appendingPathComponent("Library/Caches/Homebrew", isDirectory: true),
                homeURL.appendingPathComponent(".npm/_cacache", isDirectory: true),
                homeURL.appendingPathComponent("Library/Caches/pip", isDirectory: true),
                homeURL.appendingPathComponent("Library/Caches/CocoaPods", isDirectory: true)
            ]
        }
    }

    public func scan(categories: [CleanableCategoryKind] = CleanableCategoryKind.allCases) -> [CleanableItemSummary] {
        let fm = FileManager.default
        return categories.map { kind in
            var totalBytes: UInt64 = 0
            var itemCount = 0
            var existingPaths: [URL] = []

            for root in candidateURLs(for: kind) {
                guard fm.fileExists(atPath: root.path) else { continue }
                existingPaths.append(root)
                let (bytes, count) = measureDirectoryContents(at: root, kind: kind)
                totalBytes += bytes
                itemCount += count
            }

            return CleanableItemSummary(
                kind: kind,
                sizeBytes: totalBytes,
                itemCount: itemCount,
                paths: existingPaths
            )
        }
    }

    public func clean(categories: [CleanableCategoryKind]) -> CleanResult {
        let fm = FileManager.default
        var freedBytes: UInt64 = 0
        var removedCount = 0
        var errors: [String] = []

        for kind in categories {
            for root in candidateURLs(for: kind) {
                guard fm.fileExists(atPath: root.path) else { continue }
                guard let children = try? fm.contentsOfDirectory(
                    at: root,
                    includingPropertiesForKeys: [.isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                    options: []
                ) else { continue }

                for child in children {
                    if kind == .userCaches && protectedCacheFolderNames.contains(child.lastPathComponent) {
                        continue
                    }

                    let itemSize = allocatedSize(of: child)
                    do {
                        try fm.removeItem(at: child)
                        freedBytes += itemSize
                        removedCount += 1
                    } catch {
                        errors.append("\(child.lastPathComponent): \(error.localizedDescription)")
                    }
                }
            }
        }

        return CleanResult(freedBytes: freedBytes, removedItems: removedCount, errors: errors)
    }

    private func measureDirectoryContents(at url: URL, kind: CleanableCategoryKind) -> (UInt64, Int) {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return (0, 0)
        }

        var total: UInt64 = 0
        var count = 0
        for child in children {
            if kind == .userCaches && protectedCacheFolderNames.contains(child.lastPathComponent) {
                continue
            }
            total += allocatedSize(of: child)
            count += 1
        }
        return (total, count)
    }

    private func allocatedSize(of url: URL) -> UInt64 {
        let fm = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let values = try? url.resourceValues(forKeys: resourceKeys) else { return 0 }
        if values.isSymbolicLink == true { return 0 }
        if values.isRegularFile == true {
            return UInt64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        guard values.isDirectory == true else { return 0 }

        var total: UInt64 = 0
        if let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) {
            for case let fileURL as URL in enumerator {
                guard let fValues = try? fileURL.resourceValues(forKeys: resourceKeys),
                      fValues.isSymbolicLink != true,
                      fValues.isRegularFile == true
                else { continue }
                total += UInt64(fValues.totalFileAllocatedSize ?? fValues.fileSize ?? 0)
            }
        }
        return total
    }
}
