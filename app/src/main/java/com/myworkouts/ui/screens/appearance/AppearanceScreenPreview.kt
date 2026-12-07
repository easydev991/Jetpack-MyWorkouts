package com.myworkouts.ui.screens.appearance

import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import com.myworkouts.domain.model.AppTheme
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme

/**
 * Preview экрана «Оформление»: все комбинации isDynamicColorsAvailable
 * (true/false) × AppTheme (LIGHT, DARK, SYSTEM) — 2 × 3, по функции на
 * комбинацию, каждая со стеком светлой и тёмной аннотаций (конвенция
 * проекта: `showBackground`, `locale = "ru"`, обёртка в
 * `JetpackMyWorkoutsTheme`).
 */

@Preview(name = "Dynamic, LIGHT — Light", showBackground = true, locale = "ru")
@Preview(
    name = "Dynamic, LIGHT — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun AppearanceScreenDynamicLightPreview() {
    JetpackMyWorkoutsTheme {
        AppearanceScreenContent(state = previewState(AppTheme.LIGHT, isDynamicColorsAvailable = true))
    }
}

@Preview(name = "Dynamic, DARK — Light", showBackground = true, locale = "ru")
@Preview(
    name = "Dynamic, DARK — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun AppearanceScreenDynamicDarkPreview() {
    JetpackMyWorkoutsTheme {
        AppearanceScreenContent(state = previewState(AppTheme.DARK, isDynamicColorsAvailable = true))
    }
}

@Preview(name = "Dynamic, SYSTEM — Light", showBackground = true, locale = "ru")
@Preview(
    name = "Dynamic, SYSTEM — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun AppearanceScreenDynamicSystemPreview() {
    JetpackMyWorkoutsTheme {
        AppearanceScreenContent(state = previewState(AppTheme.SYSTEM, isDynamicColorsAvailable = true))
    }
}

@Preview(name = "No dynamic, LIGHT — Light", showBackground = true, locale = "ru")
@Preview(
    name = "No dynamic, LIGHT — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun AppearanceScreenPlainLightPreview() {
    JetpackMyWorkoutsTheme {
        AppearanceScreenContent(state = previewState(AppTheme.LIGHT, isDynamicColorsAvailable = false))
    }
}

@Preview(name = "No dynamic, DARK — Light", showBackground = true, locale = "ru")
@Preview(
    name = "No dynamic, DARK — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun AppearanceScreenPlainDarkPreview() {
    JetpackMyWorkoutsTheme {
        AppearanceScreenContent(state = previewState(AppTheme.DARK, isDynamicColorsAvailable = false))
    }
}

@Preview(name = "No dynamic, SYSTEM — Light", showBackground = true, locale = "ru")
@Preview(
    name = "No dynamic, SYSTEM — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun AppearanceScreenPlainSystemPreview() {
    JetpackMyWorkoutsTheme {
        AppearanceScreenContent(state = previewState(AppTheme.SYSTEM, isDynamicColorsAvailable = false))
    }
}

/** Test-only state для превью: колбэки пустые. */
private fun previewState(
    theme: AppTheme,
    isDynamicColorsAvailable: Boolean
) = AppearanceScreenState(
    theme = theme,
    useDynamicColors = false,
    onThemeChange = {},
    onDynamicColorsChange = {},
    isDynamicColorsAvailable = isDynamicColorsAvailable,
    onBackClick = {}
)
