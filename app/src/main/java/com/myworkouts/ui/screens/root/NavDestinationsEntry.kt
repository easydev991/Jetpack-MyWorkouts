package com.myworkouts.ui.screens.root

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavHostController
import com.myworkouts.BuildConfig
import com.myworkouts.analytics.AnalyticsEvent
import com.myworkouts.analytics.AnalyticsProvider
import com.myworkouts.analytics.UserActionType
import com.myworkouts.data.preferences.AppSettingsDataStore
import com.myworkouts.data.preferences.ReviewCountersDataStore
import com.myworkouts.domain.crash.CrashReporter
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.navigation.Screen
import com.myworkouts.ui.review.ReviewSessionHolder
import com.myworkouts.ui.screens.entry.EntryCreateScreen
import com.myworkouts.ui.screens.entry.EntrySettingsScreen
import com.myworkouts.ui.screens.entrydetail.EntryDetailScreen
import com.myworkouts.ui.screens.exercisepicker.ExercisePickerScreen
import com.myworkouts.ui.viewmodel.EntryCreateViewModel
import com.myworkouts.ui.viewmodel.EntryDetailViewModel
import com.myworkouts.ui.viewmodel.EntrySettingsViewModel
import com.myworkouts.ui.viewmodel.ExercisePickerViewModel

/*
 * Часть destination-компоузаблов `AppNavHost` — вынесена из `RootScreen.kt`
 * ради detekt `LongMethod`/`TooManyFunctions` (тот же паттерн, что у
 * destination в `NavDestinations.kt`: фабрика VM + навигационные колбэки,
 * логики нет).
 */

/**
 * `composable(Screen.EntrySettings.route) { ... }`. Экран настроек
 * видимости полей записи (entry-settings-screen): нижний бар скрыт
 * контрактом `shouldShowBottomBar`, отдельной правки не требует.
 */
@Composable
internal fun EntrySettingsNavDestination(
    navController: NavHostController,
    dataStore: AppSettingsDataStore,
    analyticsProvider: AnalyticsProvider
) {
    EntrySettingsScreen(
        viewModel =
            viewModel(
                factory = EntrySettingsViewModel.factory(dataStore, analyticsProvider)
            ),
        onBackClick = { navController.popBackStack() }
    )
}

/**
 * `composable(Screen.ExercisePicker.route) { ... }`. Выбор упражнения для
 * формы записи (exercise-picker-screen, design D1/D3). VM создаётся на
 * каждую запись в стек — поисковый запрос сбрасывается сам (новая
 * инстанция с пустым запросом). Галочка текущего выбора читается из
 * `savedStateHandle` формы ([Screen.ExercisePicker.KEY_SELECTED_EXERCISE_ID])
 * один раз при создании VM; результат выбора пишется в `savedStateHandle`
 * предыдущего entry и пикер снимается `popBackStack`. Кнопка создания
 * логирует `OPEN_EXERCISE_CREATE` и открывает [Screen.ExerciseCreate]
 * (задача 3.4, паттерн `onOpenExercise` в `NavDestinationsExercises.kt`).
 */
@Composable
internal fun ExercisePickerNavDestination(
    repository: WorkoutDataRepository,
    analyticsProvider: AnalyticsProvider,
    navController: NavHostController
) {
    val initialSelectedId =
        navController.previousBackStackEntry
            ?.savedStateHandle
            ?.get<Long>(Screen.ExercisePicker.KEY_SELECTED_EXERCISE_ID)
            ?.takeIf { it != Screen.ExercisePicker.NO_EXERCISE_ID }
    ExercisePickerScreen(
        viewModel =
            viewModel(factory = ExercisePickerViewModel.factory(repository, initialSelectedId)),
        onExerciseClick = { exerciseId ->
            navController.previousBackStackEntry
                ?.savedStateHandle
                ?.set(Screen.ExercisePicker.KEY_PICKED_EXERCISE_ID, exerciseId)
            navController.popBackStack()
        },
        onCreateExerciseClick = {
            analyticsProvider.log(AnalyticsEvent.UserAction(UserActionType.OPEN_EXERCISE_CREATE))
            navController.navigate(Screen.ExerciseCreate.createRoute())
        },
        onBackClick = { navController.popBackStack() }
    )
}

/**
 * `composable(Screen.EntryCreate.route) { ... }`. Аргумент entryId
 * выбирает режим create/edit (edit-entry): `NO_ENTRY_ID` — создание.
 *
 * Обмен с пикером упражнения через savedStateHandle (exercise-picker-screen,
 * design D3): текущий выбор формы непрерывно пишется под
 * [Screen.ExercisePicker.KEY_SELECTED_EXERCISE_ID] (пикер читает его один
 * раз при создании своего VM); результат пикера читается одноразово из
 * [Screen.ExercisePicker.KEY_PICKED_EXERCISE_ID] — ненулевое значение
 * уходит в `onExercisePicked`, ключ сбрасывается в sentinel.
 *
 * Review-параметры (add-rustore-in-app-review, 6.1 — только wiring,
 * логика хука — 7.2): гейт `BuildConfig.RUSTORE_FEATURES` вычисляется
 * ЗДЕСЬ, на вызове фабрики (не параметр dest-функции) — flavor-флаг не
 * протекает в сигнатуры навигационного слоя.
 */
@Suppress("LongParameterList")
@Composable
internal fun EntryCreateNavDestination(
    backStackEntry: NavBackStackEntry,
    repository: WorkoutDataRepository,
    dataStore: AppSettingsDataStore,
    reviewCountersDataStore: ReviewCountersDataStore,
    reviewSessionHolder: ReviewSessionHolder,
    analyticsProvider: AnalyticsProvider,
    crashReporter: CrashReporter,
    navController: NavHostController
) {
    val entryId =
        backStackEntry.arguments?.getLong(Screen.EntryCreate.ARG_ENTRY_ID)
            ?: Screen.EntryCreate.NO_ENTRY_ID
    val viewModel: EntryCreateViewModel =
        viewModel(
            factory =
                EntryCreateViewModel.factory(
                    repository,
                    entryId,
                    dataStore,
                    analyticsProvider,
                    isReviewEnabled = BuildConfig.RUSTORE_FEATURES,
                    reviewCountersDataStore = reviewCountersDataStore,
                    reviewSessionHolder = reviewSessionHolder,
                    crashReporter = crashReporter
                )
        )
    // Форма → пикер: галочка текущего выбора (StateFlow-collect отдаёт
    // текущее значение сразу — пикер всегда видит актуальный выбор)
    LaunchedEffect(viewModel) {
        viewModel.uiState.collect { state ->
            backStackEntry.savedStateHandle[Screen.ExercisePicker.KEY_SELECTED_EXERCISE_ID] =
                state.selectedExercise?.id ?: Screen.ExercisePicker.NO_EXERCISE_ID
        }
    }
    // Пикер → форма: одноразовое чтение результата — id отдаётся в VM,
    // ключ сбрасывается, чтобы выбор не сработал повторно
    LaunchedEffect(viewModel) {
        backStackEntry.savedStateHandle
            .getStateFlow(
                Screen.ExercisePicker.KEY_PICKED_EXERCISE_ID,
                Screen.ExercisePicker.NO_EXERCISE_ID
            ).collect { pickedExerciseId ->
                if (pickedExerciseId != Screen.ExercisePicker.NO_EXERCISE_ID) {
                    viewModel.onExercisePicked(pickedExerciseId)
                    backStackEntry.savedStateHandle[Screen.ExercisePicker.KEY_PICKED_EXERCISE_ID] =
                        Screen.ExercisePicker.NO_EXERCISE_ID
                }
            }
    }
    EntryCreateScreen(
        viewModel = viewModel,
        onBackClick = { navController.popBackStack() },
        onOpenSettings = { navController.navigate(Screen.EntrySettings.route) },
        onOpenPicker = { navController.navigate(Screen.ExercisePicker.route) }
    )
}

/**
 * `composable(Screen.EntryDetail.route) { ... }`. Обязательный
 * path-аргумент entryId (workout-entry-detail-screen, design Decision 1):
 * тап «Изменить» логирует `UserAction EDIT` и открывает форму
 * редактирования записи.
 */
@Composable
internal fun EntryDetailNavDestination(
    backStackEntry: NavBackStackEntry,
    repository: WorkoutDataRepository,
    analyticsProvider: AnalyticsProvider,
    crashReporter: CrashReporter,
    navController: NavHostController
) {
    val entryId = backStackEntry.arguments?.getLong(Screen.EntryDetail.ARG_ENTRY_ID) ?: 0L
    EntryDetailScreen(
        viewModel =
            viewModel(
                factory =
                    EntryDetailViewModel.factory(repository, analyticsProvider, crashReporter, entryId)
            ),
        onBackClick = { navController.popBackStack() },
        onEditClick = {
            analyticsProvider.log(AnalyticsEvent.UserAction(UserActionType.EDIT))
            navController.navigate(Screen.EntryCreate.createRoute(entryId))
        }
    )
}
