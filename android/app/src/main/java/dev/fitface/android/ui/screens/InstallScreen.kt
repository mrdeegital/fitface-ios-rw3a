package dev.fitface.android.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.LinearProgressIndicator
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
import dev.fitface.android.model.WatchFaceRecord
import dev.fitface.android.model.WatchFaceTransferState
import dev.fitface.android.storage.WatchFaceLibraryStore
import dev.fitface.android.ui.theme.FitFaceColors

@Composable
fun InstallScreen(
    deviceManager: WatchDeviceManager,
    library: WatchFaceLibraryStore,
    selectedFaceId: String?,
    onSelectFaceId: (String) -> Unit,
    onOpenHome: () -> Unit,
    onOpenDiagnostics: () -> Unit
) {
    val faces by library.watchFaces.collectAsState()
    val connState by deviceManager.connectionState.collectAsState()
    val telemetry by deviceManager.telemetry.collectAsState()
    val profile by deviceManager.selectedProfile.collectAsState()
    val transferState by deviceManager.transferState.collectAsState()

    val selectedRecord = faces.firstOrNull { it.id == selectedFaceId } ?: faces.firstOrNull()
    var pendingDeleteAndInstall by remember { mutableStateOf<Pair<InstalledWatchFaceSummary, WatchFaceRecord>?>(null) }

    pendingDeleteAndInstall?.let { (faceToDelete, target) ->
        AlertDialog(
            onDismissRequest = { pendingDeleteAndInstall = null },
            title = { Text("Konfirmasi Hapus Face Custom") },
            text = {
                Text("Hapus watch face custom \"${faceToDelete.name}\" (ID ${faceToDelete.id}, canDelete=true) lalu pasang \"${target.title}\"? Watch face bawaan pabrik (canDelete=false) tetap aman.")
            },
            confirmButton = {
                Button(
                    onClick = {
                        deviceManager.deleteCustomWatchFaceAndInstall(faceToDelete, target)
                        pendingDeleteAndInstall = null
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = FitFaceColors.Danger)
                ) { Text("Hapus & Install") }
            },
            dismissButton = {
                TextButton(onClick = { pendingDeleteAndInstall = null }) { Text("Batal") }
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
                Text("Install Watch Face", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
                TextButton(onClick = onOpenDiagnostics) { Text("Raw Logs") }
            }
        }

        if (selectedRecord != null) {
            item {
                Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("Terpilih: ${selectedRecord.title}", fontWeight = FontWeight.Bold, color = FitFaceColors.Amber)
                        Text("${selectedRecord.formattedSize} • ID ${selectedRecord.watchfaceId} • Target: ${profile.marketingName} (${profile.supportStatus.label})", fontSize = 12.sp, color = FitFaceColors.Muted)
                        if (faces.size > 1) {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                faces.take(3).forEach { f ->
                                    OutlinedButton(onClick = {
                                        onSelectFaceId(f.id)
                                        deviceManager.transferEngine.resetState()
                                    }) {
                                        Text(f.title.take(12), fontSize = 10.sp)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            item {
                Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("Pipeline Direct BLE (CMD 4:4 → 22:0 → 0x0055)", fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
                        when (val st = transferState) {
                            is WatchFaceTransferState.Idle -> {
                                Text("Siap mengirim langsung ke smartwatch melalui Xiaomi BLE V1.", fontSize = 12.sp, color = FitFaceColors.Muted)
                            }
                            is WatchFaceTransferState.SlotFullConfirmationRequired -> {
                                Text("Slot Penuh / installStatus=255 — Konfirmasi Diperlukan", fontWeight = FontWeight.Bold, color = FitFaceColors.Warning)
                                Text(st.reason, fontSize = 12.sp, color = FitFaceColors.Cream)
                                st.rawAckDiagnostic?.let {
                                    Text(it, fontFamily = FontFamily.Monospace, fontSize = 10.sp, color = FitFaceColors.Amber)
                                }
                                Text("Daftar Face di Jam (nama / id / canDelete / aktif):", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Muted)
                                st.allFacesOnWatch.forEach { f ->
                                    Text(
                                        "• ${f.name} | id=${f.id} | canDelete=${f.canDelete} | active=${f.isActive}",
                                        fontFamily = FontFamily.Monospace,
                                        fontSize = 10.sp,
                                        color = FitFaceColors.Cream
                                    )
                                }
                                st.customFaces.forEach { custom ->
                                    Button(
                                        onClick = { pendingDeleteAndInstall = custom to st.targetRecord },
                                        colors = ButtonDefaults.buttonColors(containerColor = FitFaceColors.BurntOrange),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Text("Hapus Custom \"${custom.name}\" (${custom.id}) & Install")
                                    }
                                }
                            }
                            is WatchFaceTransferState.InProgress -> {
                                Text("${st.step.label} (${(st.progress * 100).toInt()}%)", color = FitFaceColors.Amber, fontWeight = FontWeight.SemiBold)
                                LinearProgressIndicator(progress = { st.progress }, modifier = Modifier.fillMaxWidth())
                                Text(st.detail, fontSize = 12.sp, color = FitFaceColors.Cream)
                            }
                            is WatchFaceTransferState.Completed -> {
                                Text("Selesai! \"${st.faceTitle}\" (ID ${st.watchfaceId}) — verified=${st.verifiedInWatchList}", color = FitFaceColors.Success, fontWeight = FontWeight.Bold)
                            }
                            is WatchFaceTransferState.Failed -> {
                                Text("Gagal pada ${st.step.label}", color = FitFaceColors.Danger, fontWeight = FontWeight.Bold)
                                Text(st.reason, fontSize = 12.sp, color = FitFaceColors.Cream)
                                (st.rawAckDiagnostic ?: telemetry.lastRawInstallAckDiagnostic)?.let {
                                    Text(it, fontFamily = FontFamily.Monospace, fontSize = 10.sp, color = FitFaceColors.Amber)
                                }
                            }
                            is WatchFaceTransferState.Cancelled -> {
                                Text("Transfer dibatalkan. Jam tetap aman.", color = FitFaceColors.Warning, fontSize = 12.sp)
                            }
                        }

                        if (transferState.isActive) {
                            Button(
                                onClick = { deviceManager.cancelTransfer() },
                                colors = ButtonDefaults.buttonColors(containerColor = FitFaceColors.Danger),
                                modifier = Modifier.fillMaxWidth()
                            ) { Text("Batalkan Transfer") }
                        } else if (connState == BleConnectionState.AUTHENTICATED_READY) {
                            val canInstall = deviceManager.activeAdapter.supportsDirectWatchFaceInstall && telemetry.hasDataUploadChar
                            Button(
                                onClick = { deviceManager.installWatchFace(selectedRecord) },
                                enabled = canInstall,
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Text(
                                    if (deviceManager.activeAdapter.supportsDirectWatchFaceInstall)
                                        "Install ke ${profile.marketingName}"
                                    else "Adapter ${profile.marketingName} Masih Stub Eksperimental"
                                )
                            }
                        } else {
                            OutlinedButton(onClick = onOpenHome, modifier = Modifier.fillMaxWidth()) {
                                Text("Hubungkan & Autentikasi di Home Terlebih Dahulu")
                            }
                        }
                    }
                }
            }
        }

        if (telemetry.installedWatchFaces.isNotEmpty()) {
            item {
                Text("Daftar Watch Face di Jam (${telemetry.installedWatchFaces.size})", fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
            }
            items(telemetry.installedWatchFaces, key = { it.id }) { f ->
                Text(
                    "• ${f.name} | ID=${f.id} | canDelete=${f.canDelete} | aktif=${f.isActive}",
                    fontFamily = FontFamily.Monospace,
                    fontSize = 11.sp,
                    color = FitFaceColors.Muted
                )
            }
        }
    }
}
