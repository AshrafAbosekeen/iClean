import Foundation

public final class LoginItemsScanner: Sendable {
    private let homeURL: URL

    public init(homeURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeURL = homeURL
    }

    public func scan() -> [LoginAgentItem] {
        let fm = FileManager.default
        let locations: [(String, URL, Bool)] = [
            ("User Agent", homeURL.appendingPathComponent("Library/LaunchAgents", isDirectory: true), true),
            ("System Agent", URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true), false)
        ]

        var items: [LoginAgentItem] = []

        for (scope, dirURL, isUserOwned) in locations {
            guard let files = try? fm.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: nil) else {
                continue
            }
            for file in files where file.pathExtension == "plist" {
                guard let data = try? Data(contentsOf: file),
                      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
                else { continue }

                let label = (plist["Label"] as? String) ?? file.deletingPathExtension().lastPathComponent
                let program: String
                if let prog = plist["Program"] as? String {
                    program = prog
                } else if let args = plist["ProgramArguments"] as? [String], let first = args.first {
                    program = first
                } else {
                    program = file.lastPathComponent
                }

                items.append(
                    LoginAgentItem(
                        label: label,
                        program: program,
                        plistURL: file,
                        scope: scope,
                        isUserOwned: isUserOwned
                    )
                )
            }
        }

        return items.sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    public func removeUserAgent(_ item: LoginAgentItem) throws {
        guard item.isUserOwned else { return }
        try FileManager.default.trashItem(at: item.plistURL, resultingItemURL: nil)
    }
}
