import Foundation
import UIKit
import UserNotifications

public struct NavigationTestPreset: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let body: String
    public let label: String

    public static let turnRight = NavigationTestPreset(
        id: "turn_right",
        title: "→ 200 m",
        body: "Turn right\nJl. Jenderal Sudirman",
        label: "→ 200 m · Turn right"
    )

    public static let straight = NavigationTestPreset(
        id: "straight",
        title: "↑ 500 m",
        body: "Continue straight",
        label: "↑ 500 m · Continue straight"
    )
}

/// Lightweight iOS ANCS notification bridge for FitFace Live.
///
/// Works WITHOUT requiring watchface installation, WITHOUT entering a Xiaomi Auth Key,
/// and WITHOUT disconnecting Mi Fitness. Fires standard iOS Notification Center alerts
/// so you can verify real physical delivery through iOS ANCS -> Mi Fitness "Other" ->
/// Redmi Watch 3 Active (including with the iPhone 12 screen locked).
@MainActor
public final class LiveNotificationBridge: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published public private(set) var notificationPermissionGranted: Bool = false
    @Published public private(set) var countdownSeconds: Int = 0
    @Published public private(set) var lastTestSummary: String?

    private let center = UNUserNotificationCenter.current()
    private var countdownTask: Task<Void, Never>?

    public override init() {
        super.init()
        center.delegate = self
        refreshPermissionStatus()
    }

    public func refreshPermissionStatus() {
        center.getNotificationSettings { [weak self] settings in
            let granted = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            Task { @MainActor in
                self?.notificationPermissionGranted = granted
            }
        }
    }

    public func requestPermission() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            notificationPermissionGranted = granted
            if !granted {
                lastTestSummary = "Notifications disabled in iPhone Settings."
            }
            return granted
        } catch {
            lastTestSummary = error.localizedDescription
            return false
        }
    }

    /// Sends a real iOS system notification that mirrors to Redmi Watch 3 Active via ANCS
    /// (requires Share System Notifications ON and Mi Fitness -> Notifications -> "Other" ON).
    /// Setting `delaySeconds = 3` gives you time to lock your iPhone 12 screen to verify lock-screen delivery.
    public func sendANCSTest(_ preset: NavigationTestPreset, delaySeconds: Int = 3) async {
        if !notificationPermissionGranted {
            let ok = await requestPermission()
            guard ok else { return }
        }

        let content = UNMutableNotificationContent()
        content.title = preset.title
        content.body = preset.body
        content.sound = .default
        if #available(iOS 15.0, *) {
            content.interruptionLevel = .timeSensitive
        }

        let trigger: UNNotificationTrigger? = delaySeconds > 0
            ? UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(delaySeconds), repeats: false)
            : nil

        let request = UNNotificationRequest(
            identifier: "fitfacelive.nav.test.\(UUID().uuidString.prefix(8))",
            content: content,
            trigger: trigger
        )

        do {
            try await center.add(request)
            if delaySeconds > 0 {
                startCountdown(seconds: delaySeconds, preset: preset)
            } else {
                lastTestSummary = "Sent via iOS ANCS: \(preset.label)"
            }
        } catch {
            lastTestSummary = "Could not schedule iOS notification: \(error.localizedDescription)"
        }
    }

    public func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func startCountdown(seconds: Int, preset: NavigationTestPreset) {
        countdownTask?.cancel()
        countdownSeconds = seconds
        lastTestSummary = "Lock your iPhone now — firing in \(seconds)s via iOS ANCS…"
        countdownTask = Task {
            for remaining in stride(from: seconds, through: 1, by: -1) {
                self.countdownSeconds = remaining
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
            }
            self.countdownSeconds = 0
            self.lastTestSummary = "Delivered to iOS Notification Center (\(preset.label)). Check your watch."
        }
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
