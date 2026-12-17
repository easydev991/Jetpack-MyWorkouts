package com.myworkouts.ui.state

import com.myworkouts.domain.model.Exercise

/**
 * UiState экрана выбора упражнения (exercise-picker-screen, design D2):
 * поля-данные без взаимоисключающих состояний — отдельные экраны
 * Loading/Error не нужны, единственный источник — офлайн Room-Flow.
 *
 * @property query Текущий поисковый запрос
 * @property exercises Каталог, отфильтрованный по [query], в порядке
 *   репозитория (пользовательские выше, новые раньше)
 * @property selectedExerciseId id выбранного на форме упражнения —
 *   галочка текущего выбора в списке; `null` — ничего не выбрано
 * @property isLoaded Пришла ли первая эмиссия Room-потока: до неё пустой
 *   [exercises] — ещё не «пустой результат», и «Ничего не найдено»
 *   рисовать нельзя (иначе пустое состояние мигает на каждом открытии —
 *   VM пересоздаётся на каждую запись в стек)
 *
 * @see com.myworkouts.ui.viewmodel.ExercisePickerViewModel
 */
data class ExercisePickerUiState(
    val query: String,
    val exercises: List<Exercise>,
    val selectedExerciseId: Long? = null,
    val isLoaded: Boolean = false
)
