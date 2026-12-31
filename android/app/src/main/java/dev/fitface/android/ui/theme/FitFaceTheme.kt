package dev.fitface.android.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object FitFaceColors {
    val OledBlack = Color(0xFF0A0A0C)
    val Charcoal = Color(0xFF15161B)
    val CharcoalElevated = Color(0xFF1E2028)
    val Amber = Color(0xFFF59E0B)
    val BurntOrange = Color(0xFFEA580C)
    val Cream = Color(0xFFF3EFE6)
    val Muted = Color(0xFF9CA3AF)
    val Success = Color(0xFF22C55E)
    val Warning = Color(0xFFFACC15)
    val Danger = Color(0xFFEF4444)
    val Hairline = Color(0xFF2B2D36)
}

private val FitFaceDarkScheme = darkColorScheme(
    primary = FitFaceColors.Amber,
    onPrimary = Color.Black,
    secondary = FitFaceColors.BurntOrange,
    onSecondary = Color.White,
    background = FitFaceColors.OledBlack,
    onBackground = FitFaceColors.Cream,
    surface = FitFaceColors.Charcoal,
    onSurface = FitFaceColors.Cream,
    surfaceVariant = FitFaceColors.CharcoalElevated,
    onSurfaceVariant = FitFaceColors.Muted,
    error = FitFaceColors.Danger,
    onError = Color.White
)

@Composable
fun FitFaceTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = FitFaceDarkScheme,
        content = content
    )
}
