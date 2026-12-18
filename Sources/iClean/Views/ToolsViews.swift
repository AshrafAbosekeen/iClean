import SwiftUI

struct LargeFilesTabView: View {
    @Bindable var store: SystemMonitorStore
    @State private var minSizeMB = 100

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Large File Finder")
                        .font(.title2.bold())
                    Text("Spot oversized downloads, videos, and archives in your home folders")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Minimum Size", selection: $minSizeMB) {
                    Text("50 MB+").tag(50)
                    Text("100 MB+").tag(100)
                    Text("500 MB+").tag(500)
                }
                .frame(width: 150)

                Button {
                    store.scanLargeFiles(minSizeMB: minSizeMB)
                } label: {
                    Label(store.isScanningLargeFiles ? "Scanning..." : "Scan", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.isScanningLargeFiles)
            }
            .padding([.top, .horizontal], 20)

            if store.largeFiles.isEmpty && !store.isScanningLargeFiles {
                ContentUnavailableView(
                    "No Large Files Loaded",
                    systemImage: "doc.badge.ellipsis",
                    description: Text("Click Scan to search Downloads, Desktop, Documents, and Movies for files ≥ \(minSizeMB) MB.")
                )
            } else {
                Table(store.largeFiles) {
                    TableColumn("File") { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).fontWeight(.medium)
                            Text(item.folderLabel).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    TableColumn("Size") { item in
                        Text(ByteFormatter.string(from: item.sizeBytes))
                            .monospacedDigit()
                            .fontWeight(.semibold)
                    }
                    .width(95)
                    TableColumn("Actions") { item in
                        HStack(spacing: 6) {
                            Button("Reveal") {
                                store.revealInFinder(item.url)
                            }
                            Button("Trash") {
                                store.trashLargeFile(item)
                            }
                            .tint(.red)
                        }
                        .controlSize(.small)
                    }
                    .width(135)
                }
            }
        }
        .onAppear {
            if store.largeFiles.isEmpty {
                store.scanLargeFiles(minSizeMB: minSizeMB)
            }
        }
    }
}

struct AppsAndStartupTabView: View {
    @Bindable var store: SystemMonitorStore
    @State private var mode = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(mode == 0 ? "App Uninstaller" : "Login & Startup Agents")
                        .font(.title2.bold())
                    Text(mode == 0
                         ? "Remove apps along with their Library caches, logs, and preference leftovers"
                         : "Inspect background LaunchAgents that run automatically on login")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Mode", selection: $mode) {
                    Text("Apps").tag(0)
                    Text("Startup Agents").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
            }
            .padding([.top, .horizontal], 20)

            if mode == 0 {
                appsListView
            } else {
                startupListView
            }
        }
        .onAppear {
            if store.installedApps.isEmpty {
                store.scanInstalledApps()
            }
        }
    }

    private var appsListView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                Button {
                    store.scanInstalledApps()
                } label: {
                    Label(store.isScanningApps ? "Scanning..." : "Rescan Apps", systemImage: "arrow.clockwise")
                }
                .disabled(store.isScanningApps)
                .padding(.horizontal, 20)
            }

            Table(store.installedApps) {
                TableColumn("Application") { app in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).fontWeight(.medium)
                        Text("\(app.leftoverURLs.count) leftover items (\(ByteFormatter.string(from: app.leftoverSizeBytes)))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                TableColumn("Total Size") { app in
                    Text(ByteFormatter.string(from: app.totalSizeBytes))
                        .monospacedDigit()
                        .fontWeight(.semibold)
                }
                .width(95)
                TableColumn("Action") { app in
                    HStack(spacing: 6) {
                        Button("Reveal") {
                            store.revealInFinder(app.appURL)
                        }
                        Button("Trash App") {
                            store.uninstallApp(app)
                        }
                        .tint(.red)
                    }
                    .controlSize(.small)
                }
                .width(155)
            }
        }
    }

    private var startupListView: some View {
        Table(store.loginAgents) {
            TableColumn("Agent Label") { agent in
                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.label).fontWeight(.medium)
                    Text(agent.program).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            TableColumn("Scope") { agent in
                Text(agent.scope)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(agent.isUserOwned ? .blue.opacity(0.15) : .gray.opacity(0.15), in: Capsule())
            }
            .width(110)
            TableColumn("Action") { agent in
                HStack(spacing: 6) {
                    Button("Reveal") {
                        store.revealInFinder(agent.plistURL)
                    }
                    if agent.isUserOwned {
                        Button("Remove") {
                            store.removeLoginAgent(agent)
                        }
                        .tint(.red)
                    }
                }
                .controlSize(.small)
            }
            .width(140)
        }
    }
}
