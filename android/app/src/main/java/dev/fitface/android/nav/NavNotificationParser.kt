package dev.fitface.android.nav

data class ParsedNavTurn(
    val packageName: String,
    val appLabel: String,
    val title: String,
    val body: String,
    val dedupKey: String
)

/**
 * Pure Kotlin parser & deduplicator for real Google Maps and Waze Android navigation notifications.
 * Filters out non-navigation promotional/background notifications and throttles identical updates.
 */
class NavNotificationParser(private val minIntervalMs: Long = 2_500L) {
    companion object {
        const val PKG_GOOGLE_MAPS = "com.google.android.apps.maps"
        const val PKG_WAZE = "com.waze"
        val SUPPORTED_PACKAGES: Set<String> = setOf(PKG_GOOGLE_MAPS, PKG_WAZE)
    }

    private var lastKey: String? = null
    private var lastTimestampMs: Long = 0L

    fun isSupportedPackage(packageName: String): Boolean = packageName in SUPPORTED_PACKAGES

    fun parseAndFilter(
        packageName: String,
        rawTitle: String?,
        rawText: String?,
        rawSubText: String?,
        rawBigText: String?,
        isOngoing: Boolean,
        nowMs: Long = System.currentTimeMillis()
    ): ParsedNavTurn? {
        if (!isSupportedPackage(packageName)) return null
        val title = rawTitle?.trim().orEmpty()
        val bodySource = (rawBigText?.trim().takeUnless { it.isNullOrEmpty() } ?: rawText?.trim().orEmpty())
        val sub = rawSubText?.trim().orEmpty()

        if (title.isEmpty() && bodySource.isEmpty()) return null
        // Ignore non-ongoing generic Google Maps promos / review prompts
        if (packageName == PKG_GOOGLE_MAPS && !isOngoing) return null

        val appLabel = if (packageName == PKG_WAZE) "Waze" else "Google Maps"
        val formattedTitle = formatManeuverHeader(title.ifEmpty { bodySource.lineSequence().firstOrNull().orEmpty() })
        val bodyParts = listOf(bodySource, sub).filter { it.isNotEmpty() && it != title }
        val formattedBody = bodyParts.joinToString("\n").ifEmpty { formattedTitle }

        val dedupKey = "$packageName|$formattedTitle|$formattedBody"
        if (dedupKey == lastKey && (nowMs - lastTimestampMs) < minIntervalMs) {
            return null
        }
        lastKey = dedupKey
        lastTimestampMs = nowMs

        return ParsedNavTurn(
            packageName = packageName,
            appLabel = appLabel,
            title = formattedTitle.take(80),
            body = formattedBody.take(180),
            dedupKey = dedupKey
        )
    }

    fun reset() {
        lastKey = null
        lastTimestampMs = 0L
    }

    private fun formatManeuverHeader(raw: String): String {
        val lower = raw.lowercase()
        val prefix = when {
            lower.contains("u-turn") || lower.contains("putar balik") -> "↺ "
            lower.contains("sharp right") || lower.contains("turn right") || lower.contains("belok kanan") -> "→ "
            lower.contains("sharp left") || lower.contains("turn left") || lower.contains("belok kiri") -> "← "
            lower.contains("slight right") || lower.contains("keep right") || lower.contains("ambil kanan") -> "↗ "
            lower.contains("slight left") || lower.contains("keep left") || lower.contains("ambil kiri") -> "↖ "
            lower.contains("roundabout") || lower.contains("bundaran") -> "↻ "
            lower.contains("straight") || lower.contains("continue") || lower.contains("lurus") -> "↑ "
            else -> ""
        }
        return if (prefix.isNotEmpty() && !raw.startsWith(prefix.trim())) "$prefix$raw" else raw
    }
}
