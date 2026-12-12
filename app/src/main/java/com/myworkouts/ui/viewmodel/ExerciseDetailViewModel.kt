package com.myworkouts.ui.viewmodel

import android.util.Log
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.myworkouts.analytics.AnalyticsEvent
import com.myworkouts.analytics.AnalyticsProvider
import com.myworkouts.analytics.AppErrorOperation
import com.myworkouts.analytics.UserActionType
import com.myworkouts.domain.crash.CrashReporter
import com.myworkouts.domain.model.DeleteExerciseError
import com.myworkouts.domain.repository.LastActiveExerciseException
import com.myworkouts.domain.repository.LinkedEntriesDeletionException
import com.myworkouts.domain.repository.StandardExerciseDeletionException
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.ui.state.ExerciseDetailUiState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * ViewModel экрана деталей упражнения (exercise-detail-screen, tasks 1.2,
 * design D4/D6/D7): реактивный экран просмотра поверх общего каталога
 * `repository.exercises("")` с фильтром по id + трёхшаговое удаление
 * (пре-чек → алерт → confirm) — паттерн [EntryDetailViewModel], пре-чек и
 * failure-маппинг — как в [ExercisesViewModel].
 *
 * Тексты снекбара на экране — общий маппер `ui/util/DeleteErrorTexts`
 * (design D6): копия `when` в VM не делается, VM оперирует
 * типизированным [DeleteExerciseError].
 *
 * @property repository источник данных (общий KMP-репозиторий)
 * @property analyticsProvider телеметрия: user_action DELETE на
 *   подтверждении, AppError на сбое удаления (design D7)
 * @property crashReporter репортер сбоев: failure-ветка удаления
 * @property exerciseId Идентификатор отображаемого упражнения (design D4:
 *   фиксирован на время жизни экрана — параметр маршрута)
 */
class ExerciseDetailViewModel(
    private val repository: WorkoutDataRepository,
    private val analyticsProvider: AnalyticsProvider,
    private val crashReporter: CrashReporter,
    private val exerciseId: Long
) : ViewModel() {
    /** Транзитное: алерт подтверждения удаления открыт. */
    private val pendingDeleteInternal = MutableStateFlow(false)

    /** UI-флаг открытого алерта удаления. */
    val pendingDelete: StateFlow<Boolean> = pendingDeleteInternal.asStateFlow()

    /**
     * Типизированная причина для one-shot снекбара: пре-чек
     * [requestDelete] или failure [confirmDelete]; сбрасывается
     * [onErrorShown] после показа (design D6).
     */
    private val deleteErrorInternal = MutableStateFlow<DeleteExerciseError?>(null)

    /** Публичная проекция [deleteErrorInternal]: потребитель не мутирует ошибку. */
    val deleteError: StateFlow<DeleteExerciseError?> = deleteErrorInternal.asStateFlow()

    /**
     * Реактивный pre-check кеш id с записями (пре-чек [requestDelete],
     * design D6). Upstream — одна SQL-выборка (`GROUP BY exercise_id`);
     * живёт, пока экран подписан на [uiState] (combine ниже прогревает
     * кеш той же подпиской `WhileSubscribed`).
     */
    private val exerciseIdsWithLinkedEntries =
        repository
            .exerciseIdsWithLinkedEntries()
            .stateIn(
                scope = viewModelScope,
                started = SharingStarted.WhileSubscribed(defaultSubscriptionTimeoutMs()),
                initialValue = emptySet()
            )

    /**
     * UI State экрана: `Loading` до первой эмиссии, `Success` с данными
     * упражнения, `Error` если id исчез из каталога (удалено или
     * заархивировано извне — design D4). Combine с pre-check кешем —
     * прогрев той же подпиской (без `Eagerly`, см. allowlist guard-правила).
     */
    val uiState: StateFlow<ExerciseDetailUiState> =
        combine(repository.exercises(""), exerciseIdsWithLinkedEntries) { catalog, _ ->
            catalog
                .firstOrNull { it.id == exerciseId }
                ?.let(ExerciseDetailUiState::Success) ?: ExerciseDetailUiState.Error
        }.stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(defaultSubscriptionTimeoutMs()),
            initialValue = ExerciseDetailUiState.Loading
        )

    /**
     * Запрашивает удаление: если у упражнения есть записи — one-shot
     * снекбар HasLinkedEntries без алерта, иначе — алерт подтверждения
     * (синхронное решение по pre-check кешу, design D6).
     */
    fun requestDelete() {
        if (exerciseId in exerciseIdsWithLinkedEntries.value) {
            deleteErrorInternal.value = DeleteExerciseError.HasLinkedEntries
            return
        }
        pendingDeleteInternal.update { true }
    }

    /** Закрывает алерт подтверждения удаления без удаления. */
    fun cancelDelete() {
        pendingDeleteInternal.update { false }
    }

    /**
     * Подтверждает удаление из алерта: [WorkoutDataRepository.deleteExercise];
     * успех — [onDeleted] (навигация назад, каталог обновляется реактивно
     * у списка); failure — маппинг идентичен [ExercisesViewModel.confirmDelete]
     * (design D6): типизированный снекбар + лог/crash/телеметрия.
     * Действие DELETE логируется на вызове операции, до/независимо от
     * исхода (design D7).
     *
     * @param onDeleted навигационный колбэк после успешного удаления
     */
    fun confirmDelete(onDeleted: () -> Unit) {
        analyticsProvider.log(AnalyticsEvent.UserAction(UserActionType.DELETE))
        viewModelScope.launch {
            val result = repository.deleteExercise(exerciseId)
            pendingDeleteInternal.update { false }
            result
                .onSuccess {
                    deleteErrorInternal.value = null
                    onDeleted()
                }.onFailure { error ->
                    val mapped: DeleteExerciseError =
                        when (error) {
                            is LinkedEntriesDeletionException -> DeleteExerciseError.HasLinkedEntries
                            is StandardExerciseDeletionException -> DeleteExerciseError.StandardExercise
                            is LastActiveExerciseException -> DeleteExerciseError.LastActive
                            else -> DeleteExerciseError.Other
                        }
                    crashReporter.logException(error, "Удаление упражнения")
                    analyticsProvider.log(
                        AnalyticsEvent.AppError(AppErrorOperation.DELETE_EXERCISE, error)
                    )
                    Log.e(LOG_TAG, "Не удалось удалить упражнение id=$exerciseId: ${error.message}", error)
                    deleteErrorInternal.value = mapped
                }
        }
    }

    /** Сбрасывает one-shot снекбар после показа (design D6). */
    fun onErrorShown() {
        deleteErrorInternal.value = null
    }

    companion object {
        private const val LOG_TAG = "ExerciseDetailViewModel"

        /**
         * Фабрика для [androidx.lifecycle.ViewModelProvider] навигации
         * (паттерн [EntryDetailViewModel.factory]).
         *
         * @param repository источник данных
         * @param analyticsProvider провайдер телеметрии
         * @param crashReporter репортер сбоев
         * @param exerciseId Id отображаемого упражнения (параметр маршрута)
         * @return Factory для создания ViewModel
         */
        fun factory(
            repository: WorkoutDataRepository,
            analyticsProvider: AnalyticsProvider,
            crashReporter: CrashReporter,
            exerciseId: Long
        ): ViewModelProvider.Factory =
            viewModelFactory {
                initializer {
                    ExerciseDetailViewModel(repository, analyticsProvider, crashReporter, exerciseId)
                }
            }
    }
}
