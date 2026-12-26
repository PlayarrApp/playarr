package io.playarr.shared.designsystem.theme

import androidx.compose.ui.text.font.FontFamily
import org.junit.Assert.assertEquals
import org.junit.Test

class PlayarrTypographyTest {
    @Test
    fun everyMaterialStyleUsesTheProductFont() {
        val type = playarrTypography(FontFamily.Serif)
        val styles = with(type) {
            listOf(
                displayLarge, displayMedium, displaySmall, headlineLarge, headlineMedium, headlineSmall, titleLarge, titleMedium, titleSmall,
                bodyLarge, bodyMedium, bodySmall, labelLarge, labelMedium, labelSmall,
            )
        }
        styles.forEach { assertEquals(FontFamily.Serif, it.fontFamily) }
    }
}
