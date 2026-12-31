package dev.fitface.android.ui.screens

import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.fitface.android.BuildConfig
import dev.fitface.android.auth.KeystoreAuthStore
import dev.fitface.android.ble.WatchDeviceManager
import dev.fitface.android.diagnostics.DiagnosticLogger
import dev.fitface.android.model.WatchProfileCatalog
import dev.fitface.android.storage.WatchFaceLibraryStore
import dev.fitface.android.ui.theme.FitFaceColors

@Composable
fun SettingsScreen(
    deviceManager: WatchDeviceManager,
    library: WatchFaceLibraryStore,
    authStore: KeystoreAuthStore,
    onOpenDiagnostics: () -> Unit
) {
    val selectedProfile by deviceManager.selectedProfile.collectAsState()
    val scopeKey = deviceManager.activeAuthScope
    var authKeyInput by remember { mutableStateOf("") }
    var deviceIdInput by remember { mutableStateOf(authStore.loadCompanionDeviceId(scopeKey)) }
    var feedback by remember { mutableStateOf<String?>(null) }
    var hasKey by remember(scopeKey) { mutableStateOf(authStore.hasValidAuthKey(scopeKey)) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("Settings & Multi-Watch", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)

        Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("Profil Smartwatch", fontWeight = FontWeight.Bold, color = FitFaceColors.Amber)
                WatchProfileCatalog.all.forEach { profile ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        RadioButton(
                            selected = selectedProfile.id == profile.id,
                            onClick = { deviceManager.selectProfile(profile.id) }
                        )
                        Column {
                            Text(
                                "${profile.marketingName} (${profile.primaryModelCode}) — ${profile.supportStatus.label}",
                                fontSize = 13.sp,
                                color = FitFaceColors.Cream
                            )
                            Text(
                                "${profile.screenSummary} • ${profile.protocolFamily.label}",
                                fontSize = 11.sp,
                                color = FitFaceColors.Muted
                            )
                        }
                    }
                }
            }
        }

        Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Auth Key (Android Keystore • Per Perangkat)", fontWeight = FontWeight.Bold, color = FitFaceColors.Amber)
                Text(
                    "Scope: ${scopeKey ?: "default"} • Status: ${if (hasKey) "Tersimpan (terenkripsi)" else "Belum diatur"}",
                    fontFamily = FontFamily.Monospace,
                    fontSize = 11.sp,
                    color = if (hasKey) FitFaceColors.Success else FitFaceColors.Warning
                )
                OutlinedTextField(
                    value = authKeyInput,
                    onValueChange = { authKeyInput = it },
                    label = { Text("32 karakter hex Xiaomi Auth Key") },
                    visualTransformation = PasswordVisualTransformation(),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = deviceIdInput,
                    onValueChange = { deviceIdInput = it },
                    label = { Text("Companion Device ID (opsional)") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = {
                            runCatching {
                                if (authKeyInput.isNotBlank()) {
                                    authStore.saveAuthKey(authKeyInput, scopeKey)
                                    authKeyInput = ""
                                }
                                authStore.saveCompanionDeviceId(deviceIdInput, scopeKey)
                                hasKey = authStore.hasValidAuthKey(scopeKey)
                                feedback = "Kredensial tersimpan aman di Android Keystore."
                            }.onFailure { feedback = it.message }
                        },
                        modifier = Modifier.weight(1f)
                    ) { Text("Simpan Keystore") }
                    if (hasKey) {
                        OutlinedButton(onClick = {
                            authStore.deleteAuthKey(scopeKey)
                            hasKey = authStore.hasValidAuthKey(scopeKey)
                            feedback = "Auth Key perangkat dihapus dari Keystore."
                        }) { Text("Hapus") }
                    }
                }
                feedback?.let { Text(it, fontSize = 12.sp, color = FitFaceColors.Amber) }
            }
        }

        Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("FitFace v${BuildConfig.VERSION_NAME} (Code ${BuildConfig.VERSION_CODE})", fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
                Text("Safety Gate: OTA Firmware (17:*, 2:5), Factory Reset (2:10), dan RPK (20:*) diblokir permanen.", fontSize = 12.sp, color = FitFaceColors.Muted)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = {
                        library.restoreBundledWatchFaces()
                        feedback = "Sample watch face bawaan dipulihkan."
                    }, modifier = Modifier.weight(1f)) { Text("Pulihkan Sample") }
                    Button(onClick = onOpenDiagnostics, modifier = Modifier.weight(1f)) { Text("Diagnostics") }
                }
            }
        }
    }
}

@Composable
fun DiagnosticsScreen(
    deviceManager: WatchDeviceManager,
    logger: DiagnosticLogger,
    onClose: () -> Unit
) {
    val context = LocalContext.current
    val entries by logger.entries.collectAsState()
    val telemetry by deviceManager.telemetry.collectAsState()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text("Diagnostics (${entries.size})", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                TextButton(onClick = {
                    val report = deviceManager.exportDiagnosticsReport()
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, report)
                    }
                    context.startActivity(Intent.createChooser(intent, "Ekspor Laporan Diagnostik"))
                }) { Text("Ekspor") }
                TextButton(onClick = { logger.clear() }) { Text("Clear") }
                Button(onClick = onClose) { Text("Tutup") }
            }
        }

        telemetry.lastRawInstallAckDiagnostic?.let {
            Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.CharcoalElevated)) {
                Column(modifier = Modifier.padding(10.dp)) {
                    Text("Last Raw CMD 4:4 Response:", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Amber)
                    Text(it, fontFamily = FontFamily.Monospace, fontSize = 10.sp, color = FitFaceColors.Cream)
                }
            }
        }

        LazyColumn(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            items(entries.reversed(), key = { it.id }) { e ->
                Text(
                    logger.formatLine(e),
                    fontFamily = FontFamily.Monospace,
                    fontSize = 10.sp,
                    color = when (e.level) {
                        dev.fitface.android.model.DiagnosticLogEntry.Level.ERROR -> FitFaceColors.Danger
                        dev.fitface.android.model.DiagnosticLogEntry.Level.WARNING -> FitFaceColors.Warning
                        dev.fitface.android.model.DiagnosticLogEntry.Level.SUCCESS -> FitFaceColors.Success
                        dev.fitface.android.model.DiagnosticLogEntry.Level.PROTO -> FitFaceColors.Amber
                        else -> FitFaceColors.Cream
                    }
                )
            }
        }
    }
}
