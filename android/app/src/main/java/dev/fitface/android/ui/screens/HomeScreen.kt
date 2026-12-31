package dev.fitface.android.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.fitface.android.ble.WatchDeviceManager
import dev.fitface.android.model.BleConnectionState
import dev.fitface.android.model.InstalledWatchFaceSummary
import dev.fitface.android.ui.theme.FitFaceColors

@Composable
fun HomeScreen(
    deviceManager: WatchDeviceManager,
    onRequestBleScan: () -> Unit,
    onOpenInstall: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenDiagnostics: () -> Unit
) {
    val connState by deviceManager.connectionState.collectAsState()
    val telemetry by deviceManager.telemetry.collectAsState()
    val profile by deviceManager.selectedProfile.collectAsState()
    val devices by deviceManager.discoveredDevices.collectAsState()
    val isScanning by deviceManager.isScanning.collectAsState()
    val lastError by deviceManager.lastError.collectAsState()
    var facePendingDelete by remember { mutableStateOf<InstalledWatchFaceSummary?>(null) }

    if (facePendingDelete != null) {
        val face = facePendingDelete!!
        AlertDialog(
            onDismissRequest = { facePendingDelete = null },
            title = { Text("Hapus Watch Face Custom?") },
            text = {
                Text("Hapus \"${face.name}\" (ID ${face.id}, canDelete=true) dari smartwatch? Face bawaan pabrik (canDelete=false) tetap dilindungi.")
            },
            confirmButton = {
                Button(
                    onClick = {
                        deviceManager.deleteUserWatchFaceOnWatch(face)
                        facePendingDelete = null
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = FitFaceColors.Danger)
                ) { Text("Hapus") }
            },
            dismissButton = {
                TextButton(onClick = { facePendingDelete = null }) { Text("Batal") }
            }
        )
    }

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Column {
                    Text("FitFace Multi-Watch", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
                    Text("${profile.marketingName} (${profile.primaryModelCode}) • ${profile.supportStatus.label}", fontSize = 12.sp, color = FitFaceColors.Amber)
                }
                TextButton(onClick = onOpenDiagnostics) { Text("Diagnostics") }
            }
        }

        if (!lastError.isNullOrBlank()) {
            item {
                Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Danger.copy(alpha = 0.2f))) {
                    Text(lastError!!, color = FitFaceColors.Cream, fontSize = 12.sp, modifier = Modifier.padding(12.dp))
                }
            }
        }

        item {
            Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Status: ${connState.label}", fontWeight = FontWeight.SemiBold, color = FitFaceColors.Amber)
                    Text(
                        "Perangkat: ${telemetry.deviceName} • Model: ${telemetry.modelNumber ?: "-"} • FW: ${telemetry.firmwareRevision ?: "-"} • Baterai: ${telemetry.batteryPercent?.let { "$it%" } ?: "-"}",
                        fontSize = 12.sp,
                        color = FitFaceColors.Muted
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (isScanning) {
                            Button(onClick = { deviceManager.stopScan() }, modifier = Modifier.weight(1f)) { Text("Stop Scan") }
                        } else {
                            Button(onClick = onRequestBleScan, modifier = Modifier.weight(1f)) { Text("Pindai BLE") }
                        }
                        if (connState.isConnected) {
                            OutlinedButton(onClick = { deviceManager.disconnect() }, modifier = Modifier.weight(1f)) { Text("Putuskan") }
                        } else {
                            OutlinedButton(onClick = { deviceManager.reconnectLastDevice() }, modifier = Modifier.weight(1f)) { Text("Reconnect") }
                        }
                    }

                    if (connState == BleConnectionState.CONNECTED_UNAUTHENTICATED) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(onClick = { deviceManager.authenticateXiaomiV1() }, modifier = Modifier.weight(1f)) { Text("Auth Xiaomi V1") }
                            OutlinedButton(onClick = onOpenSettings, modifier = Modifier.weight(1f)) { Text("Atur Key") }
                        }
                    } else if (connState == BleConnectionState.AUTHENTICATED_READY) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = onOpenInstall,
                                modifier = Modifier.weight(1f),
                                colors = ButtonDefaults.buttonColors(containerColor = FitFaceColors.Success, contentColor = Color.Black)
                            ) { Text("Install Watch Face") }
                            OutlinedButton(onClick = { deviceManager.refreshWatchStatus() }) { Text("Segarkan") }
                        }
                    }
                }
            }
        }

        if (connState == BleConnectionState.AUTHENTICATED_READY) {
            item {
                Text(
                    "Watch Face di Jam (${telemetry.installedWatchFaces.size} • Custom ${telemetry.customWatchFaces.size}, Bawaan ${telemetry.factoryWatchFaces.size})",
                    fontWeight = FontWeight.Bold,
                    color = FitFaceColors.Cream
                )
            }
            items(telemetry.installedWatchFaces, key = { it.id }) { face ->
                Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.CharcoalElevated)) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                "${face.name}${if (face.isActive) " [AKTIF]" else ""}",
                                fontWeight = FontWeight.SemiBold,
                                color = if (face.isActive) FitFaceColors.Amber else FitFaceColors.Cream,
                                fontSize = 13.sp
                            )
                            Text(
                                "ID: ${face.id} • canDelete=${face.canDelete} • ${if (face.canDelete) "Custom" else "Bawaan Pabrik"}",
                                fontFamily = FontFamily.Monospace,
                                fontSize = 11.sp,
                                color = FitFaceColors.Muted
                            )
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            if (!face.isActive) {
                                OutlinedButton(onClick = { deviceManager.activateWatchFaceOnWatch(face.id) }) { Text("Pakai", fontSize = 11.sp) }
                            }
                            if (face.canDelete) {
                                TextButton(onClick = { facePendingDelete = face }) {
                                    Text("Hapus", color = FitFaceColors.Danger, fontSize = 11.sp)
                                }
                            }
                        }
                    }
                }
            }
        }

        item {
            Spacer(modifier = Modifier.height(4.dp))
            Text("Perangkat BLE Terdeteksi (${devices.size})", fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
        }
        items(devices, key = { it.address }) { dev ->
            Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(12.dp),
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(dev.name, fontWeight = FontWeight.SemiBold, color = FitFaceColors.Cream)
                        Text(
                            "${dev.address} • ${dev.rssi} dBm${dev.matchedProfile?.let { " • ${it.marketingName}" } ?: ""}",
                            fontSize = 11.sp,
                            fontFamily = FontFamily.Monospace,
                            color = FitFaceColors.Muted
                        )
                    }
                    Button(onClick = { deviceManager.connect(dev) }) { Text("Hubung") }
                }
            }
        }
    }
}
