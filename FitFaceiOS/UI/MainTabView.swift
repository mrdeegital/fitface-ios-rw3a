import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var bleManager: BLEWatchManager
    @State private var selectedTab: Tab = .device

    enum Tab: Hashable {
        case device
        case watchFaces
        case importFace
        case settings
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            DeviceView()
                .tabItem {
                    Label("Device", systemImage: "applewatch.radiowaves.left.and.right")
                }
                .tag(Tab.device)

            WatchFacesView(onRequestOpenDeviceTab: {
                selectedTab = .device
            })
            .tabItem {
                Label("Watch Faces", systemImage: "square.grid.2x2.fill")
            }
            .tag(Tab.watchFaces)

            ImportView(onImported: {
                selectedTab = .watchFaces
            })
            .tabItem {
                Label("Import", systemImage: "square.and.arrow.down.on.square")
            }
            .tag(Tab.importFace)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(Tab.settings)
        }
        .tint(TVATheme.amber)
    }
}
