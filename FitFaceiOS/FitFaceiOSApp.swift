import SwiftUI

@main
struct FitFaceiOSApp: App {
    @StateObject private var bleManager = BLEWatchManager()
    @StateObject private var watchFaceStore = WatchFaceStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(bleManager)
                .environmentObject(watchFaceStore)
                .tint(TVATheme.amber)
                .preferredColorScheme(.dark)
        }
    }
}
