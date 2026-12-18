import Foundation

public final class LargeFileScanner: Sendable {
    private let homeURL: URL

    public init(homeURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeURL = homeURL
    }

    public func scan(minSizeMB: Int = 100, limit: Int = 50) -> [LargeFileItem] {
        let minBytes = UInt64(max(1, minSizeMB)) * 1_048_576
        let fm = FileManager.default
        let roots: [(String, URL)] = [
            ("Downloads", homeURL.appendingPathComponent("Downloads", isDirectory: true)),
            ("Desktop", homeURL.appendingPathComponent("Desktop", isDirectory: true)),
            ("Documents", homeURL.appendingPathComponent("Documents", isDirectory: true)),
            ("Movies", homeURL.appendingPathComponent("Movies", isDirectory: true))
        ]

        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]

        var results: [LargeFileItem] = []

        for (label, root) in roots {
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else { continue }

            for case let fileURL as URL in enumerator {
                guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                      values.isSymbolicLink != true,
                      values.isRegularFile == true
                else { continue }

                let size = UInt64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                if size >= minBytes {
                    results.append(
                        LargeFileItem(
                            url: fileURL,
                            name: fileURL.lastPathComponent,
                            sizeBytes: size,
                            modifiedDate: values.contentModificationDate,
                            folderLabel: label
                        )
                    )
                }
            }
        }

        return Array(results.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(limit))
    }

    public func moveToTrash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }
}
