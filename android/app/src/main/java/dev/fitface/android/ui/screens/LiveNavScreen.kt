package dev.fitface.android.ui.screens

import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.fitface.android.ble.WatchDeviceManager
import dev.fitface.android.model.BleConnectionState
import dev.fitface.android.nav.NavNotificationListenerService
import dev.fitface.android.ui.theme.FitFaceColors

@Composable
fun LiveNavScreen(deviceManager: WatchDeviceManager) {
    val context = LocalContext.current
    val connState by deviceManager.connectionState.collectAsState()
    val wakeEnabled by deviceManager.wakeScreenEnabled.collectAsState()
    val navStatus by NavNotificationListenerService.status.collectAsState()
    val listenerGranted = NavNotificationListenerService.isPermissionGranted(context)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("Live Navigation (Android)", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
        Text(
            "Menangkap notifikasi navigasi nyata dari Google Maps & Waze via NotificationListenerService lalu meneruskannya ke jam melalui Xiaomi BLE V1 (CMD 7:0 / 7:1).",
            fontSize = 12.sp,
            color = FitFaceColors.Muted
        )

        Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Akses NotificationListenerService", fontWeight = FontWeight.Bold, color = FitFaceColors.Amber)
                Text(
                    if (listenerGranted) "Izin Notification Access AKTIF (service connected=${navStatus.listenerConnected})."
                    else "Belum aktif — buka Notification Access di Android Settings lalu aktifkan FitFace Live Navigation Listener.",
                    fontSize = 12.sp,
                    color = FitFaceColors.Cream
                )
                OutlinedButton(
                    onClick = { context.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)) },
                    modifier = Modifier.fillMaxWidth()
                ) { Text("Buka Pengaturan Notification Access") }

                ToggleRow("Teruskan Navigasi ke Jam", navStatus.forwardingEnabled) {
                    NavNotificationListenerService.setForwardingEnabled(it)
                }
                ToggleRow("Google Maps (com.google.android.apps.maps)", navStatus.googleMapsEnabled) {
                    NavNotificationListenerService.setGoogleMapsEnabled(it)
                }
                ToggleRow("Waze (com.waze)", navStatus.wazeEnabled) {
                    NavNotificationListenerService.setWazeEnabled(it)
                }
            }
        }

        Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Auto Screen Wake & Uji Notifikasi", fontWeight = FontWeight.Bold, color = FitFaceColors.Amber)
                ToggleRow(
                    "Auto Screen Wake Firmware (CMD 7:7 + 2:15)",
                    wakeEnabled ?: true,
                    enabled = connState == BleConnectionState.AUTHENTICATED_READY
                ) {
                    deviceManager.setNotificationWakeScreen(it)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = { deviceManager.sendTestNavigationNotification("→ 200 m", "Belok kanan\nJl. Jenderal Sudirman") },
                        enabled = connState == BleConnectionState.AUTHENTICATED_READY,
                        modifier = Modifier.weight(1f)
                    ) { Text("Send Test Notification") }
                    OutlinedButton(
                        onClick = { deviceManager.sendTestNavigationNotification("↑ 500 m", "Lurus terus") },
                        enabled = connState == BleConnectionState.AUTHENTICATED_READY
                    ) { Text("↑ 500 m") }
                }
                if (navStatus.forwardedCount > 0) {
                    Text(
                        "Terkirim: ${navStatus.forwardedCount}x • Terakhir (${navStatus.lastSourceApp}): ${navStatus.lastForwardedTitle ?: "-"}",
                        fontSize = 11.sp,
                        color = FitFaceColors.Success
                    )
                }
            }
        }
    }
}

@Composable
private fun ToggleRow(label: String, checked: Boolean, enabled: Boolean = true, onCheckedChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(label, fontSize = 13.sp, color = FitFaceColors.Cream, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onCheckedChange, enabled = enabled)
    }
}
