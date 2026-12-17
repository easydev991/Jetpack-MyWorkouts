package com.myworkouts.ui.screens.root

import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.myworkouts.analytics.AnalyticsEvent
import com.myworkouts.analytics.AnalyticsProvider
import com.myworkouts.analytics.AppScreen
import com.myworkouts.data.preferences.AppSettingsDataStore
import com.myworkouts.data.preferences.ReviewCountersDataStore
import com.myworkouts.domain.crash.CrashReporter
import com.myworkouts.domain.repository.WorkoutDataRepository
import com.myworkouts.domain.review.ReviewFlowLauncher
import com.myworkouts.navigation.BottomTab
import com.myworkouts.navigation.Screen
import com.myworkouts.navigation.visibleTabs
import com.myworkouts.ui.review.ReviewSessionHolder
import kotlinx.coroutines.flow.MutableStateFlow

/**
 * Корневой экран с нижней навигацией и вложенными маршрутами.
 *
 * `AppSettingsDataStore` создаётся один раз в `MyWorkoutsApplication` и
 * передаётся сюда параметром — повторное создание внутри `RootScreen`
 * приведёт к `There are multiple DataStores active for the same file`.
 *
 * @param dataStore единый экземпляр [AppSettingsDataStore] для всего приложения
 * @param repository репозиторий данных тренировок (создан в `MyWorkoutsApplication`)
 * @param reviewCountersDataStore единый экземпляр [ReviewCountersDataStore]
 * (создан в `MyWorkoutsApplication`, add-rustore-in-app-review): сброс
 * счётчиков при полном удалении данных — тот же process-singleton, что
 * используется review-флоу
 * @param reviewFlowLauncher лаунчер review-флоу (process-singleton из
 * `MyWorkoutsApplication`, add-rustore-in-app-review 6.1): flavor-реализация,
 * используется `MainViewModel` (задача 7.4); здесь только прокидка
 * @param reviewSessionHolder holder сессии review-флоу (process-singleton,
 * add-rustore-in-app-review 6.1); здесь только прокидка
 * @param crashReporter репортер сбоев (выбран в `MainActivity` по типу сборки)
 * @param pendingAddWorkout одноразовый запрос шортката «Добавить тренировку»
 * из `MainActivity` (add-workout-quick-action); сбрасывается здесь после обработки
 * @param modifier внешний модификатор для [Scaffold]
 */
@Suppress("LongParameterList")
@Composable
fun RootScreen(
    dataStore: AppSettingsDataStore,
    repository: WorkoutDataRepository,
    reviewCountersDataStore: ReviewCountersDataStore,
    reviewFlowLauncher: ReviewFlowLauncher,
    reviewSessionHolder: ReviewSessionHolder,
    analyticsProvider: AnalyticsProvider,
    crashReporter: CrashReporter,
    pendingAddWorkout: MutableStateFlow<Boolean>,
    modifier: Modifier = Modifier
) {
    val navController = rememberNavController()
    val navBackStackEntry by navController.currentBackStackEntryAsState()
    // Breadcrumbs навигации (design D3): один слушатель на
    // navController эмитит ScreenView на каждое изменение destination
    // (старт, переход, back). Маппинг route-template → AppScreen —
    // [screenForRoute]; для экранов с аргументами destination.route
    // возвращает шаблон с placeholder ({entryId}, {exerciseId}).
    // Снятие в onDispose — иначе при рекомпозиции RootScreen
    // регистрация дублируется.
    DisposableEffect(navController) {
        val listener =
            NavController.OnDestinationChangedListener { _, destination, _ ->
                val screen = screenForRoute(destination.route)
                if (screen != null) {
                    analyticsProvider.log(AnalyticsEvent.ScreenView(screen))
                }
            }
        navController.addOnDestinationChangedListener(listener)
        onDispose { navController.removeOnDestinationChangedListener(listener) }
    }
    ShortcutLaunchEffect(navController, pendingAddWorkout, analyticsProvider)
    val currentRoute = navBackStackEntry?.destination?.route
    // Настройка видимости вкладки «Упражнения» (exercises-tab, design
    // Decision 8): единая подписка здесь — значение уходит и в бар, и
    // параметром в AppNavHost (MoreScreen); запись через suspend-setter.
    val showExercisesTab by dataStore.showExercisesTab.collectAsState(initial = false)
    // Видимые вкладки = BottomTabs минус Exercises при выключенной
    // настройке (design Decision 7). Нижняя навигация только на табах;
    // на не-tab экранах (например, Appearance) её прячем, иначе лишний
    // NavigationBarItem "More" висит над TopAppBar и выглядит как регрессия.
    val tabs = visibleTabs(showExercisesTab)
    val shouldShowBottomBar = currentRoute in tabs.map { it.route }
    Scaffold(
        modifier = modifier,
        // NavigationBar сама учитывает system nav bar inset (NavigationBarDefaults.windowInsets),
        // поэтому обнуляем contentWindowInsets, иначе вложенный MainScreen вычтет его дважды
        // и FAB уедет вверх на ~2× высоту system nav bar.
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        bottomBar = {
            if (shouldShowBottomBar) {
                AppBottomBar(
                    tabs = tabs,
                    currentRoute = currentRoute,
                    onTabClick = { route ->
                        navController.navigate(route) {
                            popUpTo(navController.graph.findStartDestination().id) {
                                saveState = true
                            }
                            launchSingleTop = true
                            restoreState = true
                        }
                    }
                )
            }
        }
    ) { paddingValues ->
        AppNavHost(
            navController = navController,
            dataStore = dataStore,
            showExercisesTab = showExercisesTab,
            repository = repository,
            reviewCountersDataStore = reviewCountersDataStore,
            reviewFlowLauncher = reviewFlowLauncher,
            reviewSessionHolder = reviewSessionHolder,
            analyticsProvider = analyticsProvider,
            crashReporter = crashReporter,
            modifier = Modifier.padding(paddingValues)
        )
    }
}

/**
 * Граф навигации всех destination. Запись тоггла «Упражнения»
 * (`scope.launch`) живёт в [MoreNavDestination] — рядом с местом передачи
 * (файл `NavDestinations.kt`).
 *
 * Destination exercises регистрируется ВСЕГДА (exercises-tab, design
 * Decision 7): скрытие настройкой убирает только `NavigationBarItem`,
 * включение таба мгновенное и без перестройки графа. Сами destination
 * вынесены в `NavDestinations.kt`, `NavDestinationsEntry.kt`,
 * `NavDestinationsExercises.kt` (detekt `LongMethod`/`TooManyFunctions`);
 * регистрации сгруппированы в extension-функции [NavGraphBuilder].
 */
@Suppress("LongParameterList")
@Composable
private fun AppNavHost(
    navController: NavHostController,
    dataStore: AppSettingsDataStore,
    showExercisesTab: Boolean,
    repository: WorkoutDataRepository,
    reviewCountersDataStore: ReviewCountersDataStore,
    reviewFlowLauncher: ReviewFlowLauncher,
    reviewSessionHolder: ReviewSessionHolder,
    analyticsProvider: AnalyticsProvider,
    crashReporter: CrashReporter,
    modifier: Modifier = Modifier
) {
    val deps =
        NavHostDeps(
            navController,
            dataStore,
            repository,
            reviewCountersDataStore,
            reviewFlowLauncher,
            reviewSessionHolder,
            analyticsProvider,
            crashReporter
        )
    NavHost(
        navController = navController,
        startDestination = Screen.Main.route,
        modifier = modifier
    ) {
        tabDestinations(deps, showExercisesTab)
        contentDestinations(deps)
        entryDestinations(deps)
        createDestinations(deps)
    }
}

/**
 * Общие зависимости destination-графа: один объект вместо длинного списка
 * параметров (detekt `LongParameterList`; data class exempt —
 * `ignoreDataClasses`). internal — используется destination'ами из
 * `NavDestinations.kt` (например, [AppDataNavDestination]); создаётся в
 * [AppNavHost] на каждую рекомпозицию, поэтому актуальные значения
 * (например, стейт меню) доходят до регистраций.
 */
internal data class NavHostDeps(
    val navController: NavHostController,
    val dataStore: AppSettingsDataStore,
    val repository: WorkoutDataRepository,
    val reviewCountersDataStore: ReviewCountersDataStore,
    val reviewFlowLauncher: ReviewFlowLauncher,
    val reviewSessionHolder: ReviewSessionHolder,
    val analyticsProvider: AnalyticsProvider,
    val crashReporter: CrashReporter
)

/** Табы: main, exercises (в графе всегда), more. */
private fun NavGraphBuilder.tabDestinations(
    deps: NavHostDeps,
    showExercisesTab: Boolean
) {
    composable(Screen.Main.route) {
        MainNavDestination(
            deps.repository,
            deps.reviewCountersDataStore,
            deps.reviewFlowLauncher,
            deps.reviewSessionHolder,
            deps.analyticsProvider,
            deps.crashReporter,
            deps.navController
        )
    }
    composable(Screen.Exercises.route) {
        ExercisesNavDestination(
            deps.repository,
            deps.dataStore,
            deps.analyticsProvider,
            deps.crashReporter,
            deps.navController
        )
    }
    composable(Screen.More.route) {
        MoreNavDestination(deps.dataStore, showExercisesTab, deps.analyticsProvider, deps.navController)
    }
}

/** Не-табовые контентные экраны: appearance, appdata, overview, overview_settings. */
private fun NavGraphBuilder.contentDestinations(deps: NavHostDeps) {
    composable(Screen.Appearance.route) {
        AppearanceNavDestination(deps.dataStore, deps.analyticsProvider, deps.navController)
    }
    composable(Screen.AppData.route) {
        AppDataNavDestination(deps) { deps.navController.popBackStack() }
    }
    composable(Screen.Overview.route) {
        OverviewNavDestination(deps.repository, deps.dataStore, deps.analyticsProvider, deps.navController)
    }
    composable(Screen.OverviewSettings.route) {
        OverviewSettingsNavDestination(deps.dataStore, deps.analyticsProvider, deps.navController)
    }
}

/** Маршруты записи: entry_settings, entry_create, entry_detail. */
private fun NavGraphBuilder.entryDestinations(deps: NavHostDeps) {
    composable(Screen.EntrySettings.route) {
        EntrySettingsNavDestination(deps.navController, deps.dataStore, deps.analyticsProvider)
    }
    composable(Screen.EntryCreate.route, arguments = Screen.EntryCreate.arguments) { backStackEntry ->
        EntryCreateNavDestination(
            backStackEntry,
            deps.repository,
            deps.dataStore,
            deps.reviewCountersDataStore,
            deps.reviewSessionHolder,
            deps.analyticsProvider,
            deps.crashReporter,
            deps.navController
        )
    }
    composable(Screen.ExercisePicker.route) {
        ExercisePickerNavDestination(deps.repository, deps.analyticsProvider, deps.navController)
    }
    composable(Screen.EntryDetail.route, arguments = Screen.EntryDetail.arguments) { backStackEntry ->
        EntryDetailNavDestination(
            backStackEntry,
            deps.repository,
            deps.analyticsProvider,
            deps.crashReporter,
            deps.navController
        )
    }
}

/** Маршруты каталога: exercise_create, archived_exercises, exercise_detail, category_create. */
private fun NavGraphBuilder.createDestinations(deps: NavHostDeps) {
    composable(Screen.ExerciseCreate.route, arguments = Screen.ExerciseCreate.arguments) { backStackEntry ->
        ExerciseCreateNavDestination(
            backStackEntry = backStackEntry,
            repository = deps.repository,
            analyticsProvider = deps.analyticsProvider,
            navController = deps.navController
        )
    }
    composable(Screen.ArchivedExercises.route) {
        ArchivedExercisesNavDestination(deps.repository, deps.analyticsProvider, deps.navController)
    }
    composable(Screen.ExerciseDetail.route, arguments = Screen.ExerciseDetail.arguments) { backStackEntry ->
        ExerciseDetailNavDestination(
            backStackEntry,
            deps.repository,
            deps.analyticsProvider,
            deps.crashReporter,
            deps.navController
        )
    }
    composable(Screen.CategoryCreate.route, arguments = Screen.CategoryCreate.arguments) { backStackEntry ->
        CategoryCreateNavDestination(
            backStackEntry = backStackEntry,
            repository = deps.repository,
            analyticsProvider = deps.analyticsProvider,
            navController = deps.navController
        )
    }
}

/**
 * Маппинг route-шаблона destination в элемент аналитики [AppScreen]
 * (design D3). Экраны с аргументами имеют в route placeholder
 * ({entryId}, {exerciseId}) — ключи `Screen.*.route` совпадают с
 * шаблоном как есть. `null` — route вне таблицы (например, системные
 * destination). Таблица вместо `when` (detekt `CyclomaticComplexMethod`).
 */
private val routeToScreen =
    mapOf(
        Screen.Main.route to AppScreen.MainScreen,
        Screen.Exercises.route to AppScreen.ExercisesScreen,
        Screen.More.route to AppScreen.MoreScreen,
        Screen.Appearance.route to AppScreen.AppearanceScreen,
        Screen.AppData.route to AppScreen.AppDataScreen,
        Screen.ArchivedExercises.route to AppScreen.ArchivedExercisesScreen,
        Screen.EntryCreate.route to AppScreen.EntryCreateScreen,
        Screen.EntryDetail.route to AppScreen.EntryDetailScreen,
        Screen.EntrySettings.route to AppScreen.EntrySettingsScreen,
        Screen.ExercisePicker.route to AppScreen.ExercisePickerScreen,
        Screen.ExerciseCreate.route to AppScreen.ExerciseCreateScreen,
        Screen.ExerciseDetail.route to AppScreen.ExerciseDetailScreen,
        Screen.CategoryCreate.route to AppScreen.CategoryCreateScreen,
        Screen.Overview.route to AppScreen.OverviewScreen,
        Screen.OverviewSettings.route to AppScreen.OverviewSettingsScreen
    )

private fun screenForRoute(route: String?): AppScreen? = route?.let(routeToScreen::get)

/**
 * Нижняя навигация табов — по списку видимых вкладок [visibleTabs]
 * (exercises-tab, design Decision 7). На не-tab экранах не вызывается
 * вовсе — `Scaffold.bottomBar` вычисляется по `shouldShowBottomBar` в
 * [RootScreen].
 */
@Composable
private fun AppBottomBar(
    tabs: List<BottomTab>,
    currentRoute: String?,
    onTabClick: (route: String) -> Unit
) {
    NavigationBar {
        tabs.forEach { tab ->
            val title = stringResource(tab.titleResId)
            NavigationBarItem(
                selected = currentRoute == tab.route,
                onClick = { onTabClick(tab.route) },
                icon = {
                    // Accessibility (accessibility-semantics-fixes, design
                    // D6): null вместо дублирующего title — лейбл вкладки
                    // и так смержен с элементом, иначе TalkBack читает
                    // название дважды.
                    Icon(tab.icon, contentDescription = null)
                },
                label = { Text(title) }
            )
        }
    }
}
