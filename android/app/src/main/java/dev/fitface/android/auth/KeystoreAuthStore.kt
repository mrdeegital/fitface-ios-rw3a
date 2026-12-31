package dev.fitface.android.auth

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import dev.fitface.android.protocol.XiaomiCrypto

/**
 * Local-only Android Keystore store (AES256-GCM MasterKey + EncryptedSharedPreferences)
 * for per-device Xiaomi BLE Auth Keys and optional companion device IDs.
 * Never logs or exports raw key material.
 */
class KeystoreAuthStore(context: Context) {
    private val prefs: SharedPreferences = createEncryptedPrefs(context)

    companion object {
        private const val FILE_NAME = "fitface_keystore_auth_v1"
        private const val KEY_AUTH_PREFIX = "auth_key_hex"
        private const val KEY_DEVICE_ID_PREFIX = "companion_device_id"
        private const val KEY_SAVED_ADDRESS = "saved_ble_address"
        private const val KEY_SELECTED_PROFILE = "selected_profile_id"

        fun scopedKey(prefix: String, deviceScope: String?): String {
            val cleaned = deviceScope?.trim()?.uppercase()?.filter { it in "0123456789ABCDEF-" }.orEmpty()
            return if (cleaned.isEmpty()) prefix else "$prefix::$cleaned"
        }

        private fun createEncryptedPrefs(context: Context): SharedPreferences {
            val masterKey = MasterKey.Builder(context.applicationContext)
                .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                .build()
            return EncryptedSharedPreferences.create(
                context.applicationContext,
                FILE_NAME,
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
            )
        }
    }

    fun saveAuthKey(hexKey: String, deviceScope: String? = null) {
        val trimmed = hexKey.trim()
        val key = scopedKey(KEY_AUTH_PREFIX, deviceScope)
        if (trimmed.isEmpty()) {
            prefs.edit().remove(key).apply()
            return
        }
        XiaomiCrypto.parseAuthKey(trimmed) // validate before persisting
        prefs.edit().putString(key, trimmed).apply()
    }

    fun loadAuthKey(deviceScope: String? = null, fallbackToDefault: Boolean = true): String? {
        if (!deviceScope.isNullOrBlank()) {
            val scoped = prefs.getString(scopedKey(KEY_AUTH_PREFIX, deviceScope), null)
            if (!scoped.isNullOrBlank()) return scoped
            if (!fallbackToDefault) return null
        }
        return prefs.getString(KEY_AUTH_PREFIX, null)
    }

    fun deleteAuthKey(deviceScope: String? = null) {
        prefs.edit().remove(scopedKey(KEY_AUTH_PREFIX, deviceScope)).apply()
    }

    fun hasValidAuthKey(deviceScope: String? = null): Boolean {
        val hex = loadAuthKey(deviceScope) ?: return false
        return runCatching { XiaomiCrypto.parseAuthKey(hex) }.isSuccess
    }

    fun saveCompanionDeviceId(deviceId: String, deviceScope: String? = null) {
        val key = scopedKey(KEY_DEVICE_ID_PREFIX, deviceScope)
        val trimmed = deviceId.trim()
        if (trimmed.isEmpty()) prefs.edit().remove(key).apply()
        else prefs.edit().putString(key, trimmed).apply()
    }

    fun loadCompanionDeviceId(deviceScope: String? = null): String {
        if (!deviceScope.isNullOrBlank()) {
            prefs.getString(scopedKey(KEY_DEVICE_ID_PREFIX, deviceScope), null)?.let { return it }
        }
        return prefs.getString(KEY_DEVICE_ID_PREFIX, "") ?: ""
    }

    fun saveLastDeviceAddress(address: String?) {
        if (address.isNullOrBlank()) prefs.edit().remove(KEY_SAVED_ADDRESS).apply()
        else prefs.edit().putString(KEY_SAVED_ADDRESS, address.trim().uppercase()).apply()
    }

    fun loadLastDeviceAddress(): String? = prefs.getString(KEY_SAVED_ADDRESS, null)

    fun saveSelectedProfileId(profileId: String) {
        prefs.edit().putString(KEY_SELECTED_PROFILE, profileId).apply()
    }

    fun loadSelectedProfileId(defaultId: String): String =
        prefs.getString(KEY_SELECTED_PROFILE, defaultId) ?: defaultId
}
