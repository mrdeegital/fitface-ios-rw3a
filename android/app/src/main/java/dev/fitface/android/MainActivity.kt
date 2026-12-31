package dev.fitface.android

import android.Manifest
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bluetooth
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.Navigation
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.sp
import dev.fitface.android.ui.screens.DiagnosticsScreen
import dev.fitface.android.ui.screens.HomeScreen
import dev.fitface.android.ui.screens.ImportScreen
import dev.fitface.android.ui.screens.InstallScreen
import dev.fitface.android.ui.screens.LibraryScreen
import dev.fitface.android.ui.screens.LiveNavScreen
import dev.fitface.android.ui.screens.SettingsScreen
import dev.fitface.android.ui.theme.FitFaceColors
import dev.fitface.android.ui.theme.FitFaceTheme

enum class MainTab(val label: String, val icon: ImageVector) {
    HOME("Home", Icons.Default.Bluetooth),
    LIVE_NAV("Live Nav", Icons.Default.Navigation),
    LIBRARY("Library", Icons.Default.GridView),
    IMPORT("Import", Icons.Default.FolderOpen),
    INSTALL("Install", Icons.Default.Download),
    SETTINGS("Settings", Icons.Default.Settings)
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as FitFaceApp
        setContent {
            FitFaceTheme {
                FitFaceRoot(app)
            }
        }
    }
}

@Composable
private fun FitFaceRoot(app: FitFaceApp) {
    var currentTab by remember { mutableStateOf(MainTab.HOME) }
    var selectedFaceId by remember { mutableStateOf(app.library.watchFaces.value.firstOrNull()?.id) }
    var showDiagnostics by remember { mutableStateOf(false) }

    val blePermissions = remember {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    val permLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        if (results.values.all { it }) {
            app.deviceManager.startScan()
        }
    }

    if (showDiagnostics) {
        DiagnosticsScreen(
            deviceManager = app.deviceManager,
            logger = app.logger,
            onClose = { showDiagnostics = false }
        )
        return
    }

    Scaffold(
        containerColor = FitFaceColors.OledBlack,
        bottomBar = {
            NavigationBar(containerColor = FitFaceColors.Charcoal) {
                MainTab.entries.forEach { tab ->
                    NavigationBarItem(
                        selected = currentTab == tab,
                        onClick = { currentTab = tab },
                        icon = { Icon(tab.icon, contentDescription = tab.label) },
                        label = { Text(tab.label, fontSize = 10.sp, maxLines = 1) }
                    )
                }
            }
        }
    ) { innerPadding ->
        Box(modifier = Modifier.padding(innerPadding)) {
            when (currentTab) {
                MainTab.HOME -> HomeScreen(
                    deviceManager = app.deviceManager,
                    onRequestBleScan = { permLauncher.launch(blePermissions) },
                    onOpenInstall = {
                        selectedFaceId = selectedFaceId ?: app.library.watchFaces.value.firstOrNull()?.id
                        currentTab = MainTab.INSTALL
                    },
                    onOpenSettings = { currentTab = MainTab.SETTINGS },
                    onOpenDiagnostics = { showDiagnostics = true }
                )
                MainTab.LIVE_NAV -> LiveNavScreen(deviceManager = app.deviceManager)
                MainTab.LIBRARY -> LibraryScreen(
                    library = app.library,
                    onSelectForInstall = { rec ->
                        selectedFaceId = rec.id
                        currentTab = MainTab.INSTALL
                    },
                    onOpenImport = { currentTab = MainTab.IMPORT }
                )
                MainTab.IMPORT -> ImportScreen(
                    library = app.library,
                    onImportedAndInstall = { rec ->
                        selectedFaceId = rec.id
                        currentTab = MainTab.INSTALL
                    }
                )
                MainTab.INSTALL -> InstallScreen(
                    deviceManager = app.deviceManager,
                    library = app.library,
                    selectedFaceId = selectedFaceId,
                    onSelectFaceId = { selectedFaceId = it },
                    onOpenHome = { currentTab = MainTab.HOME },
                    onOpenDiagnostics = { showDiagnostics = true }
                )
                MainTab.SETTINGS -> SettingsScreen(
                    deviceManager = app.deviceManager,
                    library = app.library,
                    authStore = app.authStore,
                    onOpenDiagnostics = { showDiagnostics = true }
                )
            }
        }
    }
}
