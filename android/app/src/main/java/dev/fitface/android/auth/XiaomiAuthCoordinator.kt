package dev.fitface.android.auth

import android.os.Build
import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.model.DiagnosticLogEntry
import dev.fitface.android.protocol.XiaomiBleCryptoSession
import dev.fitface.android.protocol.XiaomiCrypto
import dev.fitface.android.protocol.XiaomiProtobuf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.Locale

/**
 * Coordinates the 2-round mutual Xiaomi BLE V1 authentication handshake (CMD 1:26 & CMD 1:27)
 * with watchdog timeout and zero credential logging.
 */
class XiaomiAuthCoordinator(
    private val logger: DiagnosticLogger,
    private val scope: CoroutineScope
) {
    var session: XiaomiBleCryptoSession? = null
        private set

    var onSendCommand: ((String, ByteArray) -> Unit)? = null
    var onAuthenticated: ((XiaomiBleCryptoSession) -> Unit)? = null
    var onFailed: ((String) -> Unit)? = null

    private var timeoutJob: Job? = null

    fun reset() {
        timeoutJob?.cancel()
        timeoutJob = null
        session = null
    }

    fun startHandshake(authKeyHex: String, companionDeviceId: String = "", timeoutMs: Long = 12_000L) {
        reset()
        try {
            val secretKey = XiaomiCrypto.parseAuthKey(authKeyHex)
            val newSession = XiaomiBleCryptoSession(secretKey)
            session = newSession
            val step1 = XiaomiProtobuf.buildAuthNonceCommand(newSession.phoneNonce, companionDeviceId)
            logger.proto(DiagnosticLogEntry.Category.AUTH, "Auth Step 1 (CMD 1:26): mengirim 16-byte phone nonce ke 0x0052...")
            onSendCommand?.invoke("auth_step_1", step1)
            armTimeout(timeoutMs, "menunggu Watch Nonce (CMD 1:26)")
        } catch (e: Exception) {
            val msg = e.message ?: "Auth gagal dimulai."
            logger.error(DiagnosticLogEntry.Category.AUTH, msg)
            onFailed?.invoke(msg)
        }
    }

    fun handleWatchNonce(watchNonce: ByteArray, watchHmac: ByteArray, timeoutMs: Long = 12_000L) {
        val active = session ?: return
        timeoutJob?.cancel()
        logger.proto(DiagnosticLogEntry.Category.AUTH, "Auth Step 1 RX: Watch Nonce (${watchNonce.size} B) & HMAC (${watchHmac.size} B).")
        try {
            val appConfirmHmac = active.deriveAndVerifyWatch(watchNonce, watchHmac)
            val phoneName = "${Build.MANUFACTURER} ${Build.MODEL}".trim().ifEmpty { "Android" }
            val osVer = Build.VERSION.RELEASE.substringBefore(".").toFloatOrNull() ?: 14f
            val region = Locale.getDefault().country.ifEmpty { "ID" }
            val deviceInfo = XiaomiProtobuf.buildCompanionDeviceInfo(phoneName, osVer, region)
            val encryptedDeviceInfo = active.encrypt(deviceInfo, counter = 0)
            val confirmCmd = XiaomiProtobuf.buildAuthConfirmCommand(appConfirmHmac, encryptedDeviceInfo)
            logger.success(DiagnosticLogEntry.Category.AUTH, "Watch HMAC cocok! Mengirim Auth Step 2 (CMD 1:27 AppConfirm)...")
            onSendCommand?.invoke("auth_step_2", confirmCmd)
            armTimeout(timeoutMs, "menunggu konfirmasi autentikasi (CMD 1:27)")
        } catch (e: Exception) {
            reset()
            val msg = e.message ?: "Verifikasi HMAC gagal."
            logger.error(DiagnosticLogEntry.Category.AUTH, msg)
            onFailed?.invoke(msg)
        }
    }

    fun handleAuthConfirm(ok: Boolean) {
        timeoutJob?.cancel()
        timeoutJob = null
        val active = session
        if (!ok || active == null) {
            reset()
            val msg = "Autentikasi ditolak smartwatch. Periksa Auth Key 32-hex atau tutup sementara Mi Fitness (jangan unpair/reset)."
            logger.error(DiagnosticLogEntry.Category.AUTH, msg)
            onFailed?.invoke(msg)
            return
        }
        try {
            active.markAuthenticated()
            logger.success(DiagnosticLogEntry.Category.AUTH, "Autentikasi Xiaomi BLE V1 berhasil! Enkripsi AES-128-CCM aktif.")
            onAuthenticated?.invoke(active)
        } catch (e: Exception) {
            reset()
            val msg = e.message ?: "Gagal mengaktifkan sesi."
            logger.error(DiagnosticLogEntry.Category.AUTH, msg)
            onFailed?.invoke(msg)
        }
    }

    private fun armTimeout(timeoutMs: Long, stage: String) {
        timeoutJob?.cancel()
        timeoutJob = scope.launch {
            delay(timeoutMs)
            reset()
            val msg = "Timeout (${timeoutMs / 1000}s) saat $stage. Pastikan Mi Fitness tidak mengunci sesi BLE jam."
            logger.warning(DiagnosticLogEntry.Category.AUTH, msg)
            onFailed?.invoke(msg)
        }
    }
}
