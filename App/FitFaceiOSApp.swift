import SwiftUI

@main
struct FitFaceiOSApp: App {
    @StateObject private var logger: DiagnosticLogger
    @StateObject private var library: WatchFaceLibraryStore
    @StateObject private var deviceManager: WatchDeviceManager

    init() {
        let sharedLogger = DiagnosticLogger()
        let coreData = CoreDataStack(inMemory: false)
        let sharedLibrary = WatchFaceLibraryStore(stack: coreData, logger: sharedLogger)
        let manager = WatchDeviceManager(logger: sharedLogger, library: sharedLibrary)

        _logger = StateObject(wrappedValue: sharedLogger)
        _library = StateObject(wrappedValue: sharedLibrary)
        _deviceManager = StateObject(wrappedValue: manager)
    }

    var body: some Scene {
        WindowGroup {
            MainNavigationView()
                .environmentObject(logger)
                .environmentObject(library)
                .environmentObject(deviceManager)
                .tint(TVATheme.amber)
                .preferredColorScheme(.dark)
        }
    }
}
