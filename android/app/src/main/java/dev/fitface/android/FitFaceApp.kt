package dev.fitface.android

import android.app.Application
import dev.fitface.android.auth.KeystoreAuthStore
import dev.fitface.android.ble.WatchDeviceManager
import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.storage.WatchFaceLibraryStore

class FitFaceApp : Application() {
    companion object {
        @Volatile
        var instance: FitFaceApp? = null
            private set
    }

    lateinit var logger: DiagnosticLogger
        private set
    lateinit var authStore: KeystoreAuthStore
        private set
    lateinit var library: WatchFaceLibraryStore
        private set
    lateinit var deviceManager: WatchDeviceManager
        private set

    override fun onCreate() {
        super.onCreate()
        instance = this
        logger = DiagnosticLogger()
        authStore = KeystoreAuthStore(this)
        library = WatchFaceLibraryStore(this, logger)
        deviceManager = WatchDeviceManager(this, logger, library, authStore)
    }
}
