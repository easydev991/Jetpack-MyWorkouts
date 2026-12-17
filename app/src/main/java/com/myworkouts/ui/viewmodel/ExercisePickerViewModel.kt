package com.myworkouts.ui.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.ui.state.ExercisePickerUiState
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn

/**
 * ViewModel экрана выбора упражнения (exercise-picker-screen, design D2):
 * одна подписка на `repository.exercises(query)` — фильтрация по подстроке,
 * сортировка и отсечение архивных — в репозитории.
 *
 * VM создаётся на каждую запись экрана в стек (destination-компоузабл),
 * поэтому сброс запроса при новом открытии — просто новая инстанция с
 * пустым запросом, отдельного сброса не нужно (design D1).
 *
 * @property repository Репозиторий данных тренировок
 * @param initialSelectedId id выбранного на форме упражнения — галочка
 *   текущего выбора в списке; `null` — на форме ничего не выбрано
 */
@OptIn(ExperimentalCoroutinesApi::class)
class ExercisePickerViewModel(
    private val repository: WorkoutDataRepository,
    initialSelectedId: Long? = null
) : ViewModel() {
    /** Поисковый запрос; экран передаёт изменения через [onQueryChange]. */
    private val query = MutableStateFlow("")

    /**
     * Состояние экрана: запрос + отфильтрованный каталог + текущий выбор.
     * Смена запроса пере-подписывает поток репозитория ([flatMapLatest]);
     * `WhileSubscribed` с таймаутом — повторные открытия экрана не дёргают
     * SQL (паттерн [ArchivedExercisesViewModel]). [ExercisePickerUiState.isLoaded]
     * в `initialValue` — false: до первой (асинхронной) эмиссии Room экран
     * не считает каталог пустым.
     */
    val uiState: StateFlow<ExercisePickerUiState> =
        query
            .flatMapLatest { current ->
                repository.exercises(current).map { exercises ->
                    ExercisePickerUiState(
                        query = current,
                        exercises = exercises,
                        selectedExerciseId = initialSelectedId,
                        isLoaded = true
                    )
                }
            }.stateIn(
                scope = viewModelScope,
                started = SharingStarted.WhileSubscribed(defaultSubscriptionTimeoutMs()),
                initialValue =
                    ExercisePickerUiState(
                        query = "",
                        exercises = emptyList(),
                        selectedExerciseId = initialSelectedId,
                        isLoaded = false
                    )
            )

    /** Обновляет поисковый запрос — каждое изменение пере-подписывает список. */
    fun onQueryChange(newQuery: String) {
        query.value = newQuery
    }

    companion object {
        /**
         * Фабрика для manual DI (паттерн [ExerciseCreateViewModel.factory]):
         * создаётся в destination-компоузабле `RootScreen.AppNavHost`,
         * сам экран фабрику не строит.
         *
         * @param repository Репозиторий данных тренировок
         * @param initialSelectedId id выбранного на форме упражнения;
         * `null` — на форме ничего не выбрано
         * @return Factory для создания ViewModel
         */
        fun factory(
            repository: WorkoutDataRepository,
            initialSelectedId: Long? = null
        ): ViewModelProvider.Factory =
            viewModelFactory {
                initializer {
                    ExercisePickerViewModel(repository, initialSelectedId)
                }
            }
    }
}
