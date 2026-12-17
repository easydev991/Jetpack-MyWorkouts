package com.myworkouts.ui.screens.root

import androidx.compose.runtime.Composable
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavHostController
import com.myworkouts.analytics.AnalyticsEvent
import com.myworkouts.analytics.AnalyticsProvider
import com.myworkouts.analytics.UserActionType
import com.myworkouts.data.preferences.AppSettingsDataStore
import com.myworkouts.domain.crash.CrashReporter
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.navigation.Screen
import com.myworkouts.ui.screens.exercisedetail.ExerciseDetailScreen
import com.myworkouts.ui.screens.exercises.ArchivedExercisesScreen
import com.myworkouts.ui.screens.exercises.CategoryCreateScreen
import com.myworkouts.ui.screens.exercises.ExerciseCreateScreen
import com.myworkouts.ui.screens.exercises.ExercisesScreen
import com.myworkouts.ui.viewmodel.ArchivedExercisesViewModel
import com.myworkouts.ui.viewmodel.CategoryCreateViewModel
import com.myworkouts.ui.viewmodel.ExerciseCreateViewModel
import com.myworkouts.ui.viewmodel.ExerciseDetailViewModel
import com.myworkouts.ui.viewmodel.ExercisesViewModel

/*
 * Часть destination-компоузаблов `AppNavHost` — вынесена из `RootScreen.kt`
 * ради detekt `LongMethod`/`TooManyFunctions` (тот же паттерн, что у
 * destination в `NavDestinations.kt`: фабрика VM + навигационные колбэки,
 * логики нет).
 */

/**
 * `composable(Screen.Exercises.route) { ... }`. Колбэк архива —
 * навигация на `Screen.ArchivedExercises.route` (exercises-archive,
 * tasks §6.7.a).
 */
@Composable
internal fun ExercisesNavDestination(
    repository: WorkoutDataRepository,
    dataStore: AppSettingsDataStore,
    analyticsProvider: AnalyticsProvider,
    crashReporter: CrashReporter,
    navController: NavHostController
) {
    ExercisesScreen(
        viewModel =
            viewModel(
                factory =
                    ExercisesViewModel.factory(repository, dataStore, analyticsProvider, crashReporter)
            ),
        onAddExerciseClick = { navController.navigate(Screen.ExerciseCreate.createRoute()) },
        onAddCategoryClick = { navController.navigate(Screen.CategoryCreate.createRoute()) },
        onEditExercise = { exerciseId ->
            navController.navigate(Screen.ExerciseCreate.createRoute(exerciseId))
        },
        onEditCategory = { categoryId ->
            navController.navigate(Screen.CategoryCreate.createRoute(categoryId))
        },
        onArchivedExercisesClick = {
            navController.navigate(Screen.ArchivedExercises.route)
        },
        onOpenExercise = { exerciseId ->
            // Лог OPEN_EXERCISE_DETAIL в точке тапа (design D10), затем
            // навигация на просмотр (exercise-detail-screen, tasks 2.4)
            analyticsProvider.log(
                AnalyticsEvent.UserAction(UserActionType.OPEN_EXERCISE_DETAIL)
            )
            navController.navigate(Screen.ExerciseDetail.createRoute(exerciseId))
        },
        analyticsProvider = analyticsProvider
    )
}

/** `composable(Screen.ArchivedExercises.route) { ... }`. Не-tab экран (non-tab-screen-navigation/spec.md). */
@Composable
internal fun ArchivedExercisesNavDestination(
    repository: WorkoutDataRepository,
    analyticsProvider: AnalyticsProvider,
    navController: NavHostController
) {
    ArchivedExercisesScreen(
        viewModel =
            viewModel(
                factory = ArchivedExercisesViewModel.factory(repository, analyticsProvider)
            ),
        onBackClick = { navController.popBackStack() }
    )
}

/**
 * `composable(Screen.ExerciseCreate.route) { ... }`. Query-аргумент
 * exerciseId выбирает режим create/edit (edit-delete-exercise,
 * design Decision 1), FAB «Упражнений» ведёт на createRoute().
 *
 * Запуск с экрана выбора упражнения (exercise-picker-screen, design D3):
 * `fromPicker` вычисляется по предыдущему entry стека; тогда `onSaved`
 * после сохранения возвращает id новой записи на форму записи (через
 * `savedStateHandle` entry формы) и снимает из стека и создание, и пикер
 * (`popBackStack` до `exercise_picker` включительно).
 */
@Composable
internal fun ExerciseCreateNavDestination(
    backStackEntry: NavBackStackEntry,
    repository: WorkoutDataRepository,
    analyticsProvider: AnalyticsProvider,
    navController: NavHostController
) {
    val exerciseId =
        backStackEntry.arguments?.getLong(
            Screen.ExerciseCreate.ARG_EXERCISE_ID,
            Screen.ExerciseCreate.NO_EXERCISE_ID
        )
            ?: Screen.ExerciseCreate.NO_EXERCISE_ID
    val fromPicker =
        navController.previousBackStackEntry?.destination?.route == Screen.ExercisePicker.route
    ExerciseCreateScreen(
        viewModel =
            viewModel(
                factory =
                    ExerciseCreateViewModel.factory(
                        repository,
                        exerciseId,
                        analyticsProvider
                    )
            ),
        onBackClick = { navController.popBackStack() },
        onSaved = { savedExerciseId ->
            if (fromPicker) {
                navController
                    .getBackStackEntry(Screen.EntryCreate.route)
                    .savedStateHandle[Screen.ExercisePicker.KEY_PICKED_EXERCISE_ID] =
                    savedExerciseId
                navController.popBackStack(Screen.ExercisePicker.route, inclusive = true)
            } else {
                navController.popBackStack()
            }
        }
    )
}

/**
 * `composable(Screen.CategoryCreate.route) { ... }`. Query-аргумент
 * categoryId выбирает режим create/edit (custom-categories, design
 * Decision 7), FAB вкладки «Категории» ведёт на createRoute().
 */
@Composable
internal fun CategoryCreateNavDestination(
    backStackEntry: NavBackStackEntry,
    repository: WorkoutDataRepository,
    analyticsProvider: AnalyticsProvider,
    navController: NavHostController
) {
    val categoryId =
        backStackEntry.arguments?.getLong(
            Screen.CategoryCreate.ARG_CATEGORY_ID,
            Screen.CategoryCreate.NO_CATEGORY_ID
        ) ?: Screen.CategoryCreate.NO_CATEGORY_ID
    CategoryCreateScreen(
        viewModel =
            viewModel(
                factory = CategoryCreateViewModel.factory(repository, categoryId, analyticsProvider)
            ),
        onBackClick = { navController.popBackStack() }
    )
}

/**
 * `composable(Screen.ExerciseDetail.route) { ... }`. Обязательный
 * path-аргумент exerciseId (exercise-detail-screen): «Изменить» логирует
 * `UserAction EDIT` и открывает форму редактирования упражнения
 * (паттерн [EntryDetailNavDestination]).
 */
@Composable
internal fun ExerciseDetailNavDestination(
    backStackEntry: NavBackStackEntry,
    repository: WorkoutDataRepository,
    analyticsProvider: AnalyticsProvider,
    crashReporter: CrashReporter,
    navController: NavHostController
) {
    val exerciseId = backStackEntry.arguments?.getLong(Screen.ExerciseDetail.ARG_EXERCISE_ID) ?: 0L
    ExerciseDetailScreen(
        viewModel =
            viewModel(
                factory =
                    ExerciseDetailViewModel.factory(repository, analyticsProvider, crashReporter, exerciseId)
            ),
        onBackClick = { navController.popBackStack() },
        onEditClick = {
            analyticsProvider.log(AnalyticsEvent.UserAction(UserActionType.EDIT))
            navController.navigate(Screen.ExerciseCreate.createRoute(exerciseId))
        }
    )
}
