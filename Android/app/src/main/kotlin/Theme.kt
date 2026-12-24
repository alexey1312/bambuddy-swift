package layerbay.ui

import androidx.compose.material3.ColorScheme
import androidx.compose.ui.graphics.Color

/// The colors of the app for the bars, sheets, menus and switches of Android.
/// The values are the ones of `ColorToken`, and a test of the design module compares them.
internal fun ColorScheme.withAppColors(isDark: Boolean): ColorScheme {
    val base = Color(if (isDark) 0xFF1B1E22 else 0xFFFFFFFF)
    val group = Color(if (isDark) 0xFF0D0F12 else 0xFFF2F3F5)
    val well = Color(if (isDark) 0xFF2A2F35 else 0xFFE9ECEF)
    val text = Color(if (isDark) 0xFFF6F8F9 else 0xFF171B20)
    val muted = Color(if (isDark) 0xFFB5BEC7 else 0xFF545E68)
    val divider = Color(if (isDark) 0xFF383F46 else 0xFFD9DEE2)
    val accent = Color(if (isDark) 0xFF71E2C7 else 0xFF006C61)
    val tint = Color(if (isDark) 0xFF113D35 else 0xFFD9F3EB)
    val danger = Color(if (isDark) 0xFFFF9B9F else 0xFFB62430)
    val dangerTint = Color(if (isDark) 0xFF49262D else 0xFFFFE9E9)
    return copy(
        primary = accent, onPrimary = base, primaryContainer = tint, onPrimaryContainer = accent,
        secondary = muted, onSecondary = base, secondaryContainer = tint, onSecondaryContainer = accent,
        tertiary = accent, onTertiary = base, tertiaryContainer = tint, onTertiaryContainer = accent,
        background = group, onBackground = text, surface = group, onSurface = text,
        surfaceVariant = well, onSurfaceVariant = muted, surfaceTint = group,
        surfaceBright = base, surfaceDim = group, surfaceContainerLowest = base, surfaceContainerLow = base,
        surfaceContainer = base, surfaceContainerHigh = base, surfaceContainerHighest = well,
        outline = muted, outlineVariant = divider,
        error = danger, onError = base, errorContainer = dangerTint, onErrorContainer = danger,
    )
}
