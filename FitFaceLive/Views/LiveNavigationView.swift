import SwiftUI

/// Single lightweight "Live Navigation" section added cleanly inside FitFace Live.
///
/// Honest platform boundary:
/// - Exposes ONLY controls that genuinely work on non-jailbroken iOS 16+ & Redmi Watch 3 Active.
/// - Does NOT require installing a watchface or entering a BLE Auth Key to test iOS ANCS.
/// - Does NOT show fake Google Maps / Waze interception switches (iOS sandboxes block third-party
///   apps from reading other apps' notifications or Live Activities outside EU DMA entitlements).
struct LiveNavigationView: View {
    @EnvironmentObject private var deviceManager: WatchDeviceManager
    @EnvironmentObject private var liveBridge: LiveNotificationBridge

    @State private var lockScreenDelay = true
    @State private var feedbackText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    connectionStatusCard
                    controlsCard
                    testNotificationCard
                    mapsAndWazeTruthCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(TVATheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Live Navigation")
            .onAppear {
                liveBridge.refreshPermissionStatus()
            }
        }
    }

    // MARK: - 1. Watch Connection Status

    private var connectionStatusCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("WATCH STATUS")
                            .font(.system(.caption2, design: .monospaced).weight(.bold))
                            .foregroundStyle(TVATheme.amber)
                        Text(deviceManager.connectionState == .authenticatedReady
                             ? deviceManager.telemetry.peripheralName
                             : "Redmi Watch 3 Active")
                            .font(.headline)
                            .foregroundStyle(TVATheme.cream)
                    }
                    Spacer()
                    StatusPill(
                        watchStatusBadgeText,
                        color: watchStatusColor,
                        icon: watchStatusIcon
                    )
                }

                Text(watchStatusSubtitle)
                    .font(.caption)
                    .foregroundStyle(TVATheme.muted)
            }
        }
    }

    // MARK: - 2. Real Working Notification & Wake-Screen Controls

    private var controlsCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Navigation Notifications")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("iPhone Notification Permission")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TVATheme.cream)
                        Text(liveBridge.notificationPermissionGranted
                             ? "Allowed — ready for iOS ANCS delivery"
                             : "Required to test ANCS alerts to your watch")
                            .font(.caption)
                            .foregroundStyle(TVATheme.muted)
                    }
                    Spacer()
                    if liveBridge.notificationPermissionGranted {
                        StatusPill("Enabled", color: TVATheme.success)
                    } else {
                        Button("Enable") {
                            Task { _ = await liveBridge.requestPermission() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TVATheme.amber)
                        .foregroundStyle(.black)
                        .controlSize(.small)
                    }
                }

                Divider().overlay(TVATheme.hairline)

                // Real firmware Wake Screen on Notification toggle (Xiaomi BLE V1 CMD 7:7 + CMD 2:15)
                if deviceManager.connectionState == .authenticatedReady {
                    Toggle(isOn: Binding(
                        get: { deviceManager.wakeScreenOnNotifications ?? true },
                        set: { enabled in
                            deviceManager.setNotificationWakeScreen(enabled)
                            feedbackText = enabled
                                ? "Sent Auto Screen Wake ON (CMD 7:7 + 2:15) to watch."
                                : "Sent Auto Screen Wake OFF to watch."
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto Screen Wake on Notifications")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(TVATheme.cream)
                            Text("Wakes watch display automatically when a turn alert arrives.")
                                .font(.caption)
                                .foregroundStyle(TVATheme.muted)
                        }
                    }
                    .tint(TVATheme.amber)
                } else {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "sun.max.fill")
                            .foregroundStyle(TVATheme.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto Screen Wake on Watch")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(TVATheme.cream)
                            Text("Optional: connect on the Home tab once if you want FitFace Live to switch firmware screen-wake ON (CMD 7:7). Watchface install is never required.")
                                .font(.caption)
                                .foregroundStyle(TVATheme.muted)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3. Real Hardware Test Notification (ANCS Lock-Screen OR Direct BLE V1)

    private var testNotificationCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Verify on Physical Watch")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                // Exact format preview of what reaches the watch
                VStack(alignment: .leading, spacing: 4) {
                    Text("→ 200 m")
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(TVATheme.cream)
                    Text("Turn right")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(TVATheme.cream.opacity(0.9))
                    Text("Jl. Jenderal Sudirman")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(TVATheme.charcoalElevated, in: RoundedRectangle(cornerRadius: 12))

                Toggle("Lock-screen delay (3s to lock iPhone)", isOn: $lockScreenDelay)
                    .font(.caption)
                    .foregroundStyle(TVATheme.cream)
                    .tint(TVATheme.amber)

                HStack(spacing: 10) {
                    Button {
                        sendTest(.turnRight)
                    } label: {
                        Label(
                            liveBridge.countdownSeconds > 0 ? "Firing in \(liveBridge.countdownSeconds)s…" : "Send Test Notification",
                            systemImage: "paperplane.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(TVATheme.amber)
                    .foregroundStyle(.black)
                    .disabled(liveBridge.countdownSeconds > 0)

                    Button {
                        sendTest(.straight)
                    } label: {
                        Text("↑ 500 m")
                    }
                    .buttonStyle(.bordered)
                    .disabled(liveBridge.countdownSeconds > 0)
                }

                if let summary = feedbackText ?? liveBridge.lastTestSummary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(TVATheme.amber)
                }
            }
        }
    }

    // MARK: - 4. Honest Google Maps & Waze iOS Compatibility

    private var mapsAndWazeTruthCard: some View {
        TVACard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Google Maps & Waze on iPhone 12")
                    .font(.headline)
                    .foregroundStyle(TVATheme.cream)

                // Google Maps (Supported with exact Live Activities OFF configuration)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Google Maps", systemImage: "map.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(TVATheme.cream)
                        Spacer()
                        StatusPill("Works via iOS ANCS", color: TVATheme.success)
                    }
                    Text("Configured via iPhone Settings + Mi Fitness \"Other\" (works with Windows PC turned OFF):")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                    VStack(alignment: .leading, spacing: 4) {
                        stepRow("1.", "Mi Fitness → Device → Notifications → turn \"Other\" ON (and Bluetooth (i) → Share System Notifications ON).")
                        stepRow("2.", "CRITICAL: iPhone Settings → Google Maps → Live Activities OFF, and inside Google Maps → Settings → Navigation → Glanceable directions OFF. Standard ANCS cannot forward Live Activities; turning this OFF restores turn-by-turn banners when locked/backgrounded.")
                        stepRow("3.", "iPhone Settings → Notifications → Google Maps → Allow, Lock Screen, Notification Center, Banners, Time-Sensitive ON, Show Previews: Always.")
                        stepRow("4.", "Tip: Turn on an iOS Driving Focus allowing only Google Maps so Mi Fitness \"Other\" does not buzz for unrelated apps.")
                    }
                }

                Divider().overlay(TVATheme.hairline)

                // Waze (Honest platform blocker — NO fake enable switch!)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Waze", systemImage: "car.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(TVATheme.cream)
                        Spacer()
                        StatusPill("iOS Blocker", color: TVATheme.warning)
                    }
                    Text("Waze on iOS does not post individual turn-by-turn Notification Center banners (only spoken audio and occasional hazard alerts), and iOS forbids third-party apps from reading Waze without jailbreak. Use Google Maps (above) or Apple Maps for locked-screen wrist alerts.")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                }

                Button {
                    liveBridge.openAppSettings()
                } label: {
                    Label("Open iPhone Settings", systemImage: "gear")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func sendTest(_ preset: NavigationTestPreset) {
        if deviceManager.connectionState == .authenticatedReady && !lockScreenDelay {
            deviceManager.sendNavigationTestNotification(title: preset.title, body: preset.body, autoDismissAfter: 8)
            feedbackText = "Sent directly over Xiaomi BLE V1 (CMD 7:0): \(preset.label)"
        } else {
            feedbackText = nil
            Task {
                await liveBridge.sendANCSTest(preset, delaySeconds: lockScreenDelay ? 3 : 0)
            }
        }
    }

    private func stepRow(_ num: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(num)
                .font(.caption.weight(.bold))
                .foregroundStyle(TVATheme.amber)
            Text(text)
                .font(.caption)
                .foregroundStyle(TVATheme.cream.opacity(0.9))
        }
    }

    private var watchStatusBadgeText: String {
        if deviceManager.connectionState == .authenticatedReady {
            return "BLE V1 Connected"
        }
        return liveBridge.notificationPermissionGranted ? "iOS ANCS Ready" : "Setup Needed"
    }

    private var watchStatusColor: Color {
        if deviceManager.connectionState == .authenticatedReady { return TVATheme.success }
        return liveBridge.notificationPermissionGranted ? TVATheme.amber : TVATheme.muted
    }

    private var watchStatusIcon: String {
        if deviceManager.connectionState == .authenticatedReady { return "checkmark.shield.fill" }
        return liveBridge.notificationPermissionGranted ? "bell.badge.fill" : "applewatch"
    }

    private var watchStatusSubtitle: String {
        if deviceManager.connectionState == .authenticatedReady {
            return "Direct BLE V1 channel active. You can toggle firmware Auto Screen Wake or send instant BLE test alerts. Disconnect when done so Mi Fitness resumes."
        }
        return "Mi Fitness stays 100% connected. Use Send Test Notification below to confirm your watch receives alerts through iOS ANCS + Mi Fitness \"Other\"."
    }
}
