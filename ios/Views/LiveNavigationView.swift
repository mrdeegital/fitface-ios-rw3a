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
                        sendLocalANCSTest(.turnRight)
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
                        sendLocalANCSTest(.straight)
                    } label: {
                        Text("↑ 500 m")
                    }
                    .buttonStyle(.bordered)
                    .disabled(liveBridge.countdownSeconds > 0)
                }

                if deviceManager.connectionState == .authenticatedReady {
                    Button {
                        sendDirectBLETest(.turnRight)
                    } label: {
                        Label("Kirim Test Langsung via BLE V1 (CMD 7:0)", systemImage: "dot.radiowaves.left.and.right")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                Text("Send Test Notification memicu notifikasi iOS lokal sungguhan agar diteruskan ke jam lewat iOS ANCS + Mi Fitness \"Other\".")
                    .font(.caption2)
                    .foregroundStyle(TVATheme.muted)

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

                // Google Maps / Apple Maps (Honest official iOS ANCS + Mi Fitness "Other" path)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Maps via ANCS + Mi Fitness \"Other\"", systemImage: "map.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(TVATheme.cream)
                        Spacer()
                        StatusPill("iOS ANCS", color: TVATheme.success)
                    }
                    Text("Batas iOS non-jailbreak: tidak ada intercept langsung ke Google Maps/Waze. Jalur resmi adalah notifikasi standar iOS yang diteruskan ke jam lewat ANCS + Mi Fitness kategori \"Other\" (Lainnya):")
                        .font(.caption)
                        .foregroundStyle(TVATheme.muted)
                    VStack(alignment: .leading, spacing: 4) {
                        stepRow("1.", "Aktifkan notifikasi Maps di iOS: Settings → Notifications → Google Maps (atau Apple Maps) → Allow Notifications, Lock Screen, Notification Center, Banners, Time-Sensitive ON, Show Previews: Always.")
                        stepRow("2.", "Matikan Live Activities & Glanceable directions: iPhone Settings → Google Maps → Live Activities OFF, dan di dalam Google Maps → Settings → Navigation → Glanceable directions OFF agar Google Maps memunculkan banner notifikasi standar yang bisa diteruskan ANCS.")
                        stepRow("3.", "Izinkan Mi Fitness meneruskan kategori \"Other\" (Lainnya): Mi Fitness → Device → Notifications → aktifkan \"Other\", dan di iPhone Settings → Bluetooth → (i) Redmi Watch 3 Active → aktifkan Share System Notifications (jangan pernah Forget/Unpair jam!).")
                        stepRow("4.", "Matikan Focus / Do Not Disturb (DND) yang memblokir notifikasi (atau izinkan Google Maps & FitFace Live di daftar Allowed Apps pada Focus yang aktif).")
                        stepRow("5.", "Catatan penting: petunjuk arah hanya terkirim ke jam saat aplikasi Maps benar-benar menampilkan notifikasi standar iOS (mis. saat layar terkunci / Maps di latar belakang). Nyalakan Auto Screen Wake (CMD 7:7 + 2:15) di atas agar layar jam menyala saat notif masuk.")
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
                        StatusPill("Batas iOS", color: TVATheme.warning)
                    }
                    Text("Tidak ada intercept langsung Waze di iOS non-jailbreak. Waze di iOS tidak memunculkan banner notifikasi Notification Center per belokan (hanya audio & sebagian peringatan bahaya), sehingga ANCS tidak menerima arah per belokan dari Waze. Gunakan Google Maps (dengan langkah di atas) atau Apple Maps.")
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

    private func sendLocalANCSTest(_ preset: NavigationTestPreset) {
        feedbackText = nil
        Task {
            await liveBridge.sendANCSTest(preset, delaySeconds: lockScreenDelay ? 3 : 0)
        }
    }

    private func sendDirectBLETest(_ preset: NavigationTestPreset) {
        deviceManager.sendNavigationTestNotification(title: preset.title, body: preset.body, autoDismissAfter: 8)
        feedbackText = "Sent directly over Xiaomi BLE V1 (CMD 7:0): \(preset.label)"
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
