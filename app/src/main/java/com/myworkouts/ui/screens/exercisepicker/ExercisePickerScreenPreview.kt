package com.myworkouts.ui.screens.exercisepicker

import android.content.res.Configuration
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.SearchBarValue
import androidx.compose.material3.rememberSearchBarState
import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseMeasuredBy
import com.myworkouts.ui.icons.ExerciseIcons
import com.myworkouts.ui.state.ExercisePickerUiState
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme

/**
 * Preview-компонентов экрана выбора упражнения (конвенция проекта:
 * светлая + тёмная темы, `showBackground`, `locale = "ru"`, обёртка в
 * тему приложения).
 */
private val previewPullups =
    Exercise(
        id = 1L,
        name = "Подтягивания",
        category = "PULL",
        isCustom = false,
        comment = null,
        createdAt = 0L,
        measuredBy = ExerciseMeasuredBy.REPS,
        iconNumber = ExerciseIcons.PULLUPS
    )

private val previewPlank =
    Exercise(
        id = 2L,
        name = "Планка",
        category = "CORE",
        isCustom = false,
        comment = null,
        createdAt = 0L,
        measuredBy = ExerciseMeasuredBy.TIME,
        iconNumber = ExerciseIcons.PUSHUPS
    )

private val previewCatalog = listOf(previewPullups, previewPlank)

@Preview(showBackground = true, locale = "ru")
@Preview(uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true, locale = "ru")
@Composable
internal fun ExercisePickerListPreview() {
    JetpackMyWorkoutsTheme {
        // Свёрнутый поиск: список каталога, галочка текущего выбора
        ExercisePickerScreenContent(
            state =
                ExercisePickerScreenState(
                    uiState =
                        ExercisePickerUiState(
                            query = "",
                            exercises = previewCatalog,
                            selectedExerciseId = previewPlank.id,
                            isLoaded = true
                        ),
                    searchBarState = rememberSearchBarState(),
                    textFieldState = rememberTextFieldState()
                )
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Preview(showBackground = true, locale = "ru")
@Preview(uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true, locale = "ru")
@Composable
internal fun ExercisePickerSearchResultsPreview() {
    JetpackMyWorkoutsTheme {
        // Полноэкранный поиск с результатами: после результатов — кнопка
        // создания (spec «Кнопка создания доступна в результатах поиска»)
        ExercisePickerScreenContent(
            state =
                ExercisePickerScreenState(
                    uiState =
                        ExercisePickerUiState(
                            query = "под",
                            exercises = listOf(previewPullups),
                            isLoaded = true
                        ),
                    searchBarState = rememberSearchBarState(SearchBarValue.Expanded),
                    textFieldState = rememberTextFieldState("под")
                )
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Preview(showBackground = true, locale = "ru")
@Preview(uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true, locale = "ru")
@Composable
internal fun ExercisePickerSearchEmptyPreview() {
    JetpackMyWorkoutsTheme {
        // Пустой результат: «Ничего не найдено» и кнопка по центру (spec
        // «Android — пустой результат по центру экрана»)
        ExercisePickerScreenContent(
            state =
                ExercisePickerScreenState(
                    uiState =
                        ExercisePickerUiState(
                            query = "отжим",
                            exercises = emptyList(),
                            isLoaded = true
                        ),
                    searchBarState = rememberSearchBarState(SearchBarValue.Expanded),
                    textFieldState = rememberTextFieldState("отжим")
                )
        )
    }
}
