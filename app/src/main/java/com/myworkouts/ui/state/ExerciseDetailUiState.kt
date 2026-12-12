package com.myworkouts.ui.state

import com.myworkouts.domain.model.Exercise

/**
 * UI State экрана деталей упражнения (exercise-detail-screen, tasks 1.2):
 * взаимоисключающие визуальные состояния — отдельный sealed-иерархией по
 * конвенции проекта (паритет [EntryDetailUiState]).
 */
sealed interface ExerciseDetailUiState {
    /** До первой эмиссии репозитория — пустой контент. */
    data object Loading : ExerciseDetailUiState

    /** Упражнение найдено — детали на экране. */
    data class Success(
        val data: Exercise
    ) : ExerciseDetailUiState

    /** Упражнение отсутствует в каталоге (удалено/заархивировано извне) — заглушка «не найдено». */
    data object Error : ExerciseDetailUiState
}
