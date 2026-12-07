package com.myworkouts.ui.screens.root

import androidx.compose.runtime.Composable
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
import com.myworkouts.ui.viewmodel.EntryCreateViewModel
import com.myworkouts.ui.viewmodel.EntryDetailViewModel
import com.myworkouts.ui.viewmodel.EntrySettingsViewModel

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
 * `composable(Screen.EntryCreate.route) { ... }`. Аргумент entryId
 * выбирает режим create/edit (edit-entry): `NO_ENTRY_ID` — создание.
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
    EntryCreateScreen(
        viewModel =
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
            ),
        onBackClick = { navController.popBackStack() },
        onOpenSettings = { navController.navigate(Screen.EntrySettings.route) }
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
