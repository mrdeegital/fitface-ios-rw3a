import SwiftUI

@main
struct FitFaceiOSApp: App {
    @StateObject private var logger: DiagnosticLogger
    @StateObject private var library: WatchFaceLibraryStore
    @StateObject private var deviceManager: WatchDeviceManager
    @StateObject private var liveBridge: LiveNotificationBridge

    init() {
        let sharedLogger = DiagnosticLogger()
        let coreData = CoreDataStack(inMemory: false)
        let sharedLibrary = WatchFaceLibraryStore(stack: coreData, logger: sharedLogger)
        let manager = WatchDeviceManager(logger: sharedLogger, library: sharedLibrary)
        let bridge = LiveNotificationBridge()

        _logger = StateObject(wrappedValue: sharedLogger)
        _library = StateObject(wrappedValue: sharedLibrary)
        _deviceManager = StateObject(wrappedValue: manager)
        _liveBridge = StateObject(wrappedValue: bridge)
    }

    var body: some Scene {
        WindowGroup {
            MainNavigationView()
                .environmentObject(logger)
                .environmentObject(library)
                .environmentObject(deviceManager)
                .environmentObject(liveBridge)
                .tint(TVATheme.amber)
                .preferredColorScheme(.dark)
        }
    }
}
