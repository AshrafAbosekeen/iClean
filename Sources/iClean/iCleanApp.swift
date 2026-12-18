import SwiftUI

@main
struct iCleanApp: App {
    @State private var store = SystemMonitorStore()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView(store: store)
        } label: {
            Label {
                Text("iClean \(Int(store.cpu.totalUsedPercent))%")
            } icon: {
                Image(systemName: menuBarIconName)
            }
        }
        .menuBarExtraStyle(.window)

        Window("iClean Dashboard", id: "dashboard") {
            DashboardView(store: store)
        }
    }

    private var menuBarIconName: String {
        switch store.overallHealth {
        case .optimal: return "bolt.shield"
        case .moderate: return "exclamationmark.shield"
        case .strained: return "flame.fill"
        }
    }
}
