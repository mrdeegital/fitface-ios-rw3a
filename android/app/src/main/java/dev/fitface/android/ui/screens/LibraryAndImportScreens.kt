package dev.fitface.android.ui.screens

import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.fitface.android.model.WatchFaceOrigin
import dev.fitface.android.model.WatchFaceRecord
import dev.fitface.android.model.WatchFaceValidationReport
import dev.fitface.android.parser.WatchFaceParser
import dev.fitface.android.storage.WatchFaceLibraryStore
import dev.fitface.android.ui.theme.FitFaceColors

@Composable
fun LibraryScreen(
    library: WatchFaceLibraryStore,
    onSelectForInstall: (WatchFaceRecord) -> Unit,
    onOpenImport: () -> Unit
) {
    val faces by library.watchFaces.collectAsState()

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("Library (${faces.size})", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
                Button(onClick = onOpenImport) { Text("Impor .bin/.face") }
            }
        }
        items(faces, key = { it.id }) { rec ->
            val preview = remember(rec.id) { library.previewBitmap(rec) }
            Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
                Row(modifier = Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (preview != null) {
                        Image(
                            bitmap = preview.asImageBitmap(),
                            contentDescription = rec.title,
                            modifier = Modifier
                                .size(68.dp, 80.dp)
                                .clip(RoundedCornerShape(12.dp))
                        )
                    }
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(rec.title, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
                        Text("${rec.format.shortBadge} • ${rec.formattedSize} • ID ${rec.watchfaceId}", fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = FitFaceColors.Muted)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(onClick = { onSelectForInstall(rec) }) { Text("Install", fontSize = 12.sp) }
                            OutlinedButton(onClick = { library.toggleFavorite(rec) }) { Text(if (rec.isFavorite) "★" else "☆") }
                            TextButton(onClick = { library.delete(rec) }) { Text("Hapus", color = FitFaceColors.Danger, fontSize = 12.sp) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ImportScreen(
    library: WatchFaceLibraryStore,
    onImportedAndInstall: (WatchFaceRecord) -> Unit
) {
    val context = LocalContext.current
    var selectedName by remember { mutableStateOf<String?>(null) }
    var selectedBytes by remember { mutableStateOf<ByteArray?>(null) }
    var report by remember { mutableStateOf<WatchFaceValidationReport?>(null) }
    var statusMessage by remember { mutableStateOf<String?>(null) }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        var displayName = "watchface.bin"
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) displayName = c.getString(0) ?: displayName
        }
        val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        if (bytes != null) {
            selectedName = displayName
            selectedBytes = bytes
            report = WatchFaceParser.parse(bytes, displayName)
            statusMessage = null
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("Impor Watch Face (.bin / .face)", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
        Text(
            "Safety Gate memvalidasi header Xiaomi V3 (00 00 06 07 00 02 00 01) dan resolusi thumbnail 156×182, serta memblokir OTA/ZIP/RPK/V2/Fit3.",
            fontSize = 12.sp,
            color = FitFaceColors.Muted
        )

        Button(
            onClick = { picker.launch(arrayOf("*/*")) },
            modifier = Modifier.fillMaxWidth()
        ) { Text("Pilih File .bin / .face dari Penyimpanan") }

        report?.let { r ->
            Card(colors = CardDefaults.cardColors(containerColor = FitFaceColors.Charcoal)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(selectedName ?: "-", fontWeight = FontWeight.Bold, color = FitFaceColors.Cream)
                    Text(
                        r.summary,
                        fontSize = 12.sp,
                        color = if (r.isSafeToInstallViaBle) FitFaceColors.Success else FitFaceColors.Danger
                    )
                    Text("SHA-256: ${r.sha256Hex.take(24)}...", fontFamily = FontFamily.Monospace, fontSize = 11.sp, color = FitFaceColors.Muted)
                    r.checks.forEach { chk ->
                        Text(
                            "${if (chk.passed) "✓" else "✕"} ${chk.title}: ${chk.detail}",
                            fontSize = 11.sp,
                            color = if (chk.passed) FitFaceColors.Cream else FitFaceColors.Danger
                        )
                    }
                    if (r.isSafeToInstallViaBle && selectedBytes != null && selectedName != null) {
                        Button(
                            onClick = {
                                runCatching {
                                    library.importWatchFace(selectedBytes!!, selectedName!!, WatchFaceOrigin.IMPORTED_FILE)
                                }.onSuccess { saved ->
                                    statusMessage = "Berhasil diimpor: ${saved.title}"
                                    onImportedAndInstall(saved)
                                }.onFailure { err ->
                                    statusMessage = "Gagal impor: ${err.message}"
                                }
                            },
                            modifier = Modifier.fillMaxWidth()
                        ) { Text("Simpan ke Library & Lanjut Install") }
                    }
                }
            }
        }

        statusMessage?.let { Text(it, fontSize = 12.sp, color = FitFaceColors.Amber) }
    }
}
