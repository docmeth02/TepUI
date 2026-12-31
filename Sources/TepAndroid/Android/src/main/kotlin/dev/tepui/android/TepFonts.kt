package dev.tepui.android

import androidx.compose.ui.text.font.DeviceFontFamilyName
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextGeometricTransform
import java.io.File

/** The narrow letters that every Android has. */
private val condensed = FontFamily(
    listOf(FontWeight.Light, FontWeight.Normal, FontWeight.Medium, FontWeight.Bold).flatMap { weight ->
        listOf(FontStyle.Normal, FontStyle.Italic).map { Font(DeviceFontFamilyName("sans-serif-condensed"), weight, it) }
    },
)

/** Null for the font of the theme. */
internal fun tepFontFamily(isMonospaced: Boolean, isSerif: Boolean, width: Float, face: TepFontFace? = null): FontFamily? = when {
    face != null -> face.family
    isMonospaced -> FontFamily.Monospace
    isSerif -> FontFamily.Serif
    width < -0.0625f -> condensed
    else -> null
}

/** What the family has no letters for: they are drawn narrower or wider. */
internal fun tepFontFeatures(hasEqualDigits: Boolean, smallCaps: String?): String? = listOfNotNull(
    "tnum".takeIf { hasEqualDigits },
    when (smallCaps) {
        "small-caps" -> "smcp"
        "unicase" -> "c2sc"
        "all-small-caps" -> "smcp, c2sc"
        else -> null
    },
).joinToString().ifEmpty { null }

internal fun tepFontTransform(isMonospaced: Boolean, isSerif: Boolean, width: Float): TextGeometricTransform? {
    val hasFamily = !isMonospaced && !isSerif
    val scale = when {
        width < -0.375f -> if (hasFamily) 0.8f else 0.7f
        width < -0.0625f -> if (hasFamily) 1f else 0.85f
        width < 0.0625f -> 1f
        else -> 1.2f
    }
    return if (scale == 1f) null else TextGeometricTransform(scaleX = scale)
}

/** A font that the app names: one of its own files, or a family that the system may have. */
data class TepFontFace(val name: String, val file: String?, val weight: Int, val isItalic: Boolean) {
    val family: FontFamily get() = families.getOrPut(this) {
        val own = file?.let(::File)?.takeIf { it.canRead() }
        if (this == serif) {
            FontFamily.Serif
        } else if (own != null) {
            FontFamily(Font(own, FontWeight(weight.coerceIn(1, 1000)), if (isItalic) FontStyle.Italic else FontStyle.Normal))
        } else {
            FontFamily(listOf(FontWeight.Normal, FontWeight.Medium, FontWeight.Bold).map { Font(DeviceFontFamilyName(name), it) })
        }
    }

    companion object {
        val serif = TepFontFace("serif", null, 400, false)
        private val families = java.util.concurrent.ConcurrentHashMap<TepFontFace, FontFamily>()

        operator fun invoke(json: org.json.JSONObject?): TepFontFace? = json?.let {
            TepFontFace(it.optString("family"), if (it.has("file")) it.getString("file") else null, it.optInt("weight", 400), it.optBoolean("isItalic"))
        }
    }
}
