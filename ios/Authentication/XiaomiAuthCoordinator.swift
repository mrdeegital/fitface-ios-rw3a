import Foundation
import UIKit

/// Coordinates the 2-round mutual Xiaomi BLE V1 authentication handshake (`CMD 1:26` & `CMD 1:27`)
/// with watchdog timeout and zero credential bypass.
@MainActor
public final class XiaomiAuthCoordinator {
    public private(set) var session: XiaomiBLECryptoSession?
    public var onSendCommand: ((String, Data) -> Void)?
    public var onAuthenticated: ((XiaomiBLECryptoSession) -> Void)?
    public var onFailed: ((String) -> Void)?

    private let logger: DiagnosticLogger
    private var timeoutTask: Task<Void, Never>?

    public init(logger: DiagnosticLogger) {
        self.logger = logger
    }

    public func reset() {
        timeoutTask?.cancel()
        timeoutTask = nil
        session = nil
    }

    public func startHandshake(authKeyHex: String, companionDeviceID: String = "", timeoutSeconds: TimeInterval = 12) {
        reset()

        do {
            let secretKey = try XiaomiCrypto.parseAuthKey(hexString: authKeyHex)
            let newSession = try XiaomiBLECryptoSession(secretKey: secretKey)
            self.session = newSession

            let step1 = try XiaomiProtobuf.buildAuthNonceCommand(
                phoneNonce: newSession.phoneNonce,
                deviceID: companionDeviceID
            )
            logger.proto(.auth, "Auth Step 1 (CMD 1:26): mengirim 16-byte phone nonce ke 0x0052...")
            onSendCommand?("auth_step_1", step1)
            armTimeout(seconds: timeoutSeconds, stage: "menunggu Watch Nonce (CMD 1:26)")
        } catch {
            logger.error(.auth, "Auth gagal dimulai: \(error.localizedDescription)")
            onFailed?(error.localizedDescription)
        }
    }

    public func handleWatchNonce(watchNonce: Data, watchHMAC: Data, timeoutSeconds: TimeInterval = 12) {
        guard let session else { return }
        timeoutTask?.cancel()
        logger.proto(.auth, "Auth Step 1 RX: Watch Nonce (\(watchNonce.count) B) & HMAC (\(watchHMAC.count) B).")

        do {
            let appConfirmHMAC = try session.deriveAndVerifyWatch(watchNonce: watchNonce, watchHMAC: watchHMAC)
            let majorOS = Float(UIDevice.current.systemVersion.split(separator: ".").first.flatMap { Int($0) } ?? 17)
            let region = Locale.current.region?.identifier ?? "ID"
            let deviceInfo = XiaomiProtobuf.buildCompanionDeviceInfo(
                phoneName: UIDevice.current.model,
                osVersion: majorOS,
                region: region
            )
            let encryptedDeviceInfo = try session.encrypt(plaintext: deviceInfo, counter: 0)
            let confirmCmd = try XiaomiProtobuf.buildAuthConfirmCommand(
                encryptedNonces: appConfirmHMAC,
                encryptedDeviceInfo: encryptedDeviceInfo
            )
            logger.success(.auth, "Watch HMAC cocok! Mengirim Auth Step 2 (CMD 1:27 AppConfirm)...")
            onSendCommand?("auth_step_2", confirmCmd)
            armTimeout(seconds: timeoutSeconds, stage: "menunggu konfirmasi autentikasi (CMD 1:27)")
        } catch {
            reset()
            logger.error(.auth, error.localizedDescription)
            onFailed?(error.localizedDescription)
        }
    }

    public func handleAuthConfirm(ok: Bool) {
        timeoutTask?.cancel()
        timeoutTask = nil

        guard ok, let session else {
            reset()
            let msg = "Autentikasi ditolak smartwatch. Periksa kembali Auth Key 32-hex atau tutup sementara Mi Fitness di App Switcher."
            logger.error(.auth, msg)
            onFailed?(msg)
            return
        }

        do {
            try session.markAuthenticated()
            logger.success(.auth, "Autentikasi Xiaomi BLE V1 berhasil! Enkripsi AES-128-CCM aktif.")
            onAuthenticated?(session)
        } catch {
            reset()
            logger.error(.auth, error.localizedDescription)
            onFailed?(error.localizedDescription)
        }
    }

    private func armTimeout(seconds: TimeInterval, stage: String) {
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.reset()
            let msg = "Timeout (\(Int(seconds))s) saat \(stage). Pastikan Mi Fitness tidak mengunci sesi BLE jam."
            self.logger.warning(.auth, msg)
            self.onFailed?(msg)
        }
    }
}
