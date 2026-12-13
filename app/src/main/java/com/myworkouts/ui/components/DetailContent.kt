package com.myworkouts.ui.components

import android.content.res.Configuration
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import com.myworkouts.domain.model.AppTheme
import com.myworkouts.ui.icons.ExerciseIcon
import com.myworkouts.ui.icons.ExerciseIcons
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme

/**
 * Общий скелет «по центру, без Card» для деталей записи и упражнения:
 * иконка (если известна), название, значение, мета-строка и комментарий
 * в тональном блоке (spec «Переиспользование контента деталей»).
 *
 * Различия экранов — параметры: [commentContainerColor] (`surfaceVariant` /
 * `surfaceContainerHigh`) и [commentContentPadding] (12 / 16h-12v).
 * Цвет headline и стили остальных слотов (включая мета-строку —
 * стандартный `bodyMedium`, design D6) фиксированы внутри — совпадают
 * на обоих экранах. Пустой/blank комментарий — блок не рисуется
 * (слот не резервируется).
 */
@Suppress("LongParameterList")
@Composable
internal fun DetailContent(
    iconNumber: Int?,
    title: String,
    headline: String,
    meta: String,
    comment: String?,
    commentContainerColor: Color,
    commentContentPadding: PaddingValues,
    modifier: Modifier = Modifier
) {
    Column(
        modifier =
            modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        ExerciseIcon(iconNumber = iconNumber)
        Text(
            text = title,
            style = MaterialTheme.typography.titleLarge,
            textAlign = TextAlign.Center
        )
        Text(
            text = headline,
            style = MaterialTheme.typography.headlineMedium,
            color = MaterialTheme.colorScheme.primary
        )
        Text(
            text = meta,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        if (!comment.isNullOrBlank()) {
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(12.dp),
                color = commentContainerColor
            ) {
                Text(
                    text = comment,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(commentContentPadding)
                )
            }
        }
    }
}

// ---------- Превью (locale ru, Light/Dark пары) ----------

/** Обёртка превью: тема + фон (прецедент — ExerciseDetailScreen.kt). */
@Composable
private fun PreviewScaffold(
    appTheme: AppTheme,
    content: @Composable () -> Unit
) {
    JetpackMyWorkoutsTheme(appTheme = appTheme) {
        Surface(color = MaterialTheme.colorScheme.background) {
            Box(modifier = Modifier.fillMaxSize()) {
                content()
            }
        }
    }
}

/** Вариант «запись»: surfaceVariant + паддинг 12 (контракт D1). */
@Composable
private fun PreviewContent(comment: String?) {
    DetailContent(
        iconNumber = ExerciseIcons.PULLUPS,
        title = "Подтягивания",
        headline = "3×12",
        meta = "Сегодня, 14:30",
        comment = comment,
        commentContainerColor = MaterialTheme.colorScheme.surfaceVariant,
        commentContentPadding = PaddingValues(12.dp)
    )
}

@Preview(name = "С комментарием — Light", showBackground = true, locale = "ru")
@Composable
private fun DetailContentWithCommentLightPreview() {
    PreviewScaffold(appTheme = AppTheme.LIGHT) {
        PreviewContent(comment = "Хват сверху, без раскачки")
    }
}

@Preview(name = "С комментарием — Dark", showBackground = true, locale = "ru", uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
private fun DetailContentWithCommentDarkPreview() {
    PreviewScaffold(appTheme = AppTheme.DARK) {
        PreviewContent(comment = "Хват сверху, без раскачки")
    }
}

@Preview(name = "Без комментария — Light", showBackground = true, locale = "ru")
@Composable
private fun DetailContentNoCommentLightPreview() {
    PreviewScaffold(appTheme = AppTheme.LIGHT) {
        PreviewContent(comment = null)
    }
}

@Preview(
    name = "Без комментария — Dark",
    showBackground = true,
    locale = "ru",
    uiMode = Configuration.UI_MODE_NIGHT_YES
)
@Composable
private fun DetailContentNoCommentDarkPreview() {
    PreviewScaffold(appTheme = AppTheme.DARK) {
        PreviewContent(comment = null)
    }
}

/** Вариант «упражнение»: surfaceContainerHigh + паддинг 16h/12v (контракт D1). */
@Composable
private fun ExerciseVariantPreviewContent() {
    DetailContent(
        iconNumber = ExerciseIcons.PULLUPS,
        title = "Подтягивания",
        headline = "3×12",
        meta = "Сегодня, 14:30",
        comment = "Хват сверху, без раскачки",
        commentContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
        commentContentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp)
    )
}

@Preview(name = "Вариант упражнения — Light", showBackground = true, locale = "ru")
@Composable
private fun DetailContentExerciseVariantLightPreview() {
    PreviewScaffold(appTheme = AppTheme.LIGHT) {
        ExerciseVariantPreviewContent()
    }
}

@Preview(
    name = "Вариант упражнения — Dark",
    showBackground = true,
    locale = "ru",
    uiMode = Configuration.UI_MODE_NIGHT_YES
)
@Composable
private fun DetailContentExerciseVariantDarkPreview() {
    PreviewScaffold(appTheme = AppTheme.DARK) {
        ExerciseVariantPreviewContent()
    }
}
