package com.myworkouts.ui.screens.more

import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme

/**
 * Preview общей кнопки экрана «Ещё» (конвенция проекта: светлая + тёмная
 * темы, `showBackground`, `locale = "ru"`, обёртка в
 * `JetpackMyWorkoutsTheme`).
 */

@Preview(name = "ScreenButton — Light", showBackground = true, locale = "ru")
@Preview(
    name = "ScreenButton — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun ScreenButtonPreview() {
    JetpackMyWorkoutsTheme {
        ScreenButton(text = "Оформление приложения", onClick = {})
    }
}
