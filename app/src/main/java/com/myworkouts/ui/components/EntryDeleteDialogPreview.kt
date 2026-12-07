package com.myworkouts.ui.components

import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme

/**
 * Preview алерта подтверждения удаления записи (конвенция проекта:
 * светлая + тёмная темы, `showBackground`, `locale = "ru"`, обёртка в
 * `JetpackMyWorkoutsTheme`).
 */

@Preview(name = "EntryDeleteDialog — Light", showBackground = true, locale = "ru")
@Preview(
    name = "EntryDeleteDialog — Dark",
    uiMode = Configuration.UI_MODE_NIGHT_YES,
    showBackground = true,
    locale = "ru"
)
@Composable
private fun EntryDeleteDialogPreview() {
    JetpackMyWorkoutsTheme {
        EntryDeleteDialog(
            itemName = "Приседания",
            onConfirm = {},
            onCancel = {}
        )
    }
}
