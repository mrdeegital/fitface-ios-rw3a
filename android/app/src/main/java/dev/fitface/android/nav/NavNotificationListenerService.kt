package dev.fitface.android.nav

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import dev.fitface.android.FitFaceApp
import dev.fitface.android.model.DiagnosticLogEntry
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class LiveNavStatus(
    val listenerConnected: Boolean = false,
    val forwardingEnabled: Boolean = true,
    val googleMapsEnabled: Boolean = true,
    val wazeEnabled: Boolean = true,
    val forwardedCount: Int = 0,
    val lastForwardedTitle: String? = null,
    val lastForwardedBody: String? = null,
    val lastSourceApp: String? = null
)

/**
 * Real Android NotificationListenerService intercepting active Google Maps & Waze
 * turn-by-turn notifications and forwarding them over Xiaomi BLE V1 (CMD 7:0 / 7:1).
 */
class NavNotificationListenerService : NotificationListenerService() {
    companion object {
        private val _status = MutableStateFlow(LiveNavStatus())
        val status: StateFlow<LiveNavStatus> = _status.asStateFlow()

        private val parser = NavNotificationParser()

        fun setForwardingEnabled(enabled: Boolean) {
            _status.value = _status.value.copy(forwardingEnabled = enabled)
        }

        fun setGoogleMapsEnabled(enabled: Boolean) {
            _status.value = _status.value.copy(googleMapsEnabled = enabled)
        }

        fun setWazeEnabled(enabled: Boolean) {
            _status.value = _status.value.copy(wazeEnabled = enabled)
        }

        fun isPermissionGranted(context: Context): Boolean {
            val enabledListeners = Settings.Secure.getString(
                context.contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            val component = ComponentName(context, NavNotificationListenerService::class.java)
            return enabledListeners.contains(component.flattenToString()) ||
                enabledListeners.contains(component.flattenToShortString())
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        _status.value = _status.value.copy(listenerConnected = true)
        FitFaceApp.instance?.logger?.success(
            DiagnosticLogEntry.Category.NAV,
            "NotificationListenerService terhubung (siap meneruskan Google Maps & Waze ke jam)."
        )
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        _status.value = _status.value.copy(listenerConnected = false)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val item = sbn ?: return
        val st = _status.value
        if (!st.forwardingEnabled) return

        val pkg = item.packageName ?: return
        if (pkg == NavNotificationParser.PKG_GOOGLE_MAPS && !st.googleMapsEnabled) return
        if (pkg == NavNotificationParser.PKG_WAZE && !st.wazeEnabled) return
        if (!parser.isSupportedPackage(pkg)) return

        val extras = item.notification?.extras ?: return
        val parsed = parser.parseAndFilter(
            packageName = pkg,
            rawTitle = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            rawText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            rawSubText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString(),
            rawBigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            isOngoing = item.isOngoing
        ) ?: return

        val app = FitFaceApp.instance ?: return
        val sent = app.deviceManager.forwardNavigationNotification(
            title = parsed.title,
            body = parsed.body,
            appName = parsed.appLabel
        )
        if (sent) {
            _status.value = st.copy(
                forwardedCount = st.forwardedCount + 1,
                lastForwardedTitle = parsed.title,
                lastForwardedBody = parsed.body,
                lastSourceApp = parsed.appLabel
            )
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        val pkg = sbn?.packageName ?: return
        if (!parser.isSupportedPackage(pkg)) return
        parser.reset()
        FitFaceApp.instance?.deviceManager?.dismissLastNavigationNotification()
    }
}
