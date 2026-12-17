# non-tab-screen-navigation Specification

## Purpose

Метаданные маршрутов навигации: sealed-класс `Screen` с маршрутами
внекладочных экранов и `BottomTab` с UI-метаданными вкладок нижней
навигации.

## Requirements

### Requirement: Screen sealed class holds only route

`Screen` SHALL be `sealed class Screen(val route: String)` and SHALL
NOT contain `icon`, `titleResId`, or other UI metadata. Each subclass
is an `object` with a unique `route` string. `Screen` SHALL be the
single source of truth for navigation route strings.

#### Scenario: Registered destinations use Screen routes

- **WHEN** the navigation graph in `RootScreen` is composed
- **THEN** it uses `Screen.Main.route`, `Screen.Exercises.route`,
  `Screen.More.route`, `Screen.Appearance.route`, `Screen.AppData.route`,
  `Screen.EntryCreate.route`, `Screen.ExerciseCreate.route`,
  `Screen.ArchivedExercises.route`, `Screen.EntrySettings.route`,
  `Screen.CategoryCreate.route`, `Screen.Overview.route`,
  `Screen.OverviewSettings.route`, `Screen.EntryDetail.route`,
  `Screen.ExerciseDetail.route`, `Screen.ExercisePicker.route` as the
  registered destinations

#### Scenario: Screen has only route parameter

- **WHEN** `Screen` is inspected
- **THEN** it exposes exactly one parameter: `val route: String`
- **AND** it does NOT expose `icon` or `titleResId` properties

#### Scenario: Appearance object added to sealed Screen

- **WHEN** `Screen.Appearance` is referenced
- **THEN** `Screen.Appearance.route == "appearance"`
- **AND** `Screen.Appearance` is an `object` instance of `Screen`

#### Scenario: AppData object added to sealed Screen

- **WHEN** `Screen.AppData` is referenced
- **THEN** `Screen.AppData.route == "app_data"`
- **AND** `Screen.AppData` is an `object` instance of `Screen`

#### Scenario: Exercises object added to sealed Screen

- **WHEN** `Screen.Exercises` is referenced
- **THEN** `Screen.Exercises.route == "exercises"`
- **AND** `Screen.Exercises` is an `object` instance of `Screen`

#### Scenario: ArchivedExercises object added to sealed Screen

- **WHEN** `Screen.ArchivedExercises` is referenced
- **THEN** `Screen.ArchivedExercises.route == "archived_exercises"`
- **AND** `Screen.ArchivedExercises` is an `object` instance of
  `Screen`
- **AND** `Screen.ArchivedExercises` НЕ входит в `BottomTabs` —
  паттерн `Screen.Appearance`

#### Scenario: EntrySettings object added to sealed Screen

- **WHEN** `Screen.EntrySettings` is referenced
- **THEN** `Screen.EntrySettings.route == "entry_settings"`
- **AND** `Screen.EntrySettings` is an `object` instance of `Screen`
- **AND** `Screen.EntrySettings` НЕ входит в `BottomTabs` — паттерн
  `Screen.Appearance` (системная панель навигации — см.
  `entry-settings-screen/spec.md`)
- **AND** нижняя навигация приложения скрыта при активном маршруте
  `entry_settings` — как на экране создания/изменения записи

### Requirement: BottomTab data class holds tab UI metadata

`BottomTab` SHALL be a `data class` with parameters `route: String`,
`icon: ImageVector`, and `titleResId: Int`, used to populate the
`NavigationBar` in `RootScreen`. `BottomTabs: List<BottomTab>` SHALL list
exactly the tabs that appear in the bottom navigation, in left-to-right
order, and SHALL remain the full static list.

#### Scenario: BottomTabs contains Main, Exercises and More

- **WHEN** `BottomTabs` is iterated
- **THEN** the routes are `["main", "exercises", "more"]` in that order
- **AND** no entry has route `"appearance"`, `"app_data"` or
  `"archived_exercises"`
- **AND** entries: `Screen.Main.route` (icon `Icons.Filled.Home`, title
  `R.string.workouts_title`), `Screen.Exercises.route` (icon
  `Icons.Filled.FitnessCenter`, title `R.string.exercises_title`),
  `Screen.More.route` (icon `Icons.Filled.Menu`, title
  `R.string.more_title`) — Exercises between Main and More

#### Scenario: Non-tab screens are excluded from BottomTabs

- **WHEN** `Screen.Appearance`, `Screen.AppData` или
  `Screen.ArchivedExercises` проверяются на членство
- **THEN** они SHALL NOT быть в `BottomTabs` (они не являются
  tab-экранами)

#### Scenario: Runtime visibility is governed elsewhere

- **WHEN** the `show_exercises_tab` setting is off
- **THEN** runtime visibility of individual tabs is NOT filtered in
  `BottomTabs` — it is governed by `tab-navigation/spec.md` (the
  Exercises entry is hidden when the setting is off)
- **AND** `BottomTabs` remains the full static list (order and membership
  — single source of truth)

#### Scenario: NavigationBar iterates BottomTabs

- **WHEN** `RootScreen` is composed
- **THEN** its `NavigationBar` iterates `BottomTabs` (not a screen-level
  list) to render `NavigationBarItem`s

### Requirement: ExerciseCreate object added to sealed Screen

`Screen.ExerciseCreate` SHALL быть `object ExerciseCreate : Screen(route =
"exercise_create?exerciseId={exerciseId}")` с query-параметром
`exerciseId` — паттерн `Screen.EntryCreate`. Объект SHALL содержать
константу `ARG_EXERCISE_ID`, `NO_EXERCISE_ID`, фабрику маршрута
`createRoute(...)` и `arguments`. `Screen` остаётся единственным
источником истины для строк навигационных маршрутов.

#### Scenario: Константы и аргументы объекта

- **WHEN** объявляется `Screen.ExerciseCreate`
- **THEN** он содержит `const val ARG_EXERCISE_ID: String = "exerciseId"`,
  `const val NO_EXERCISE_ID: Long = -1L`, фабрику маршрута
  `fun createRoute(exerciseId: Long = NO_EXERCISE_ID) =
  "exercise_create?$ARG_EXERCISE_ID=$exerciseId"` и
  `val arguments = listOf(navArgument(ARG_EXERCISE_ID) { type =
  NavType.LongType; defaultValue = NO_EXERCISE_ID })`

#### Scenario: ExerciseCreate object added to sealed Screen

- **WHEN** `Screen.ExerciseCreate` is referenced
- **THEN** `Screen.ExerciseCreate.route ==
  "exercise_create?exerciseId={exerciseId}"`
- **AND** `Screen.ExerciseCreate` declared as `object` inside sealed
  `Screen`

#### Scenario: Фабрика маршрута с exerciseId

- **WHEN** `Screen.ExerciseCreate.createRoute(7)` вычислен
- **THEN** результат `"exercise_create?exerciseId=7"`
- **AND** `Screen.ExerciseCreate.NO_EXERCISE_ID == -1L`

#### Scenario: Create-режим без параметра

- **WHEN** `Screen.ExerciseCreate.createRoute()` вычислен без аргумента
- **THEN** результат `"exercise_create?exerciseId=-1"`
- **AND** `exerciseId == NO_EXERCISE_ID` соответствует create-режиму

#### Scenario: NavHost registers ExerciseCreate destination

- **WHEN** `RootScreen` is composed
- **THEN** `NavHost` has a
  `composable(Screen.ExerciseCreate.route, arguments = ...) { ... }`
  destination рядом с `EntryCreate`
- **AND** `exerciseId` из аргументов backStackEntry передаётся в фабрику
  `ExerciseCreateViewModel`
- **AND** значение `exerciseId` читается из
  `backStackEntry.arguments?.getLong(ARG_EXERCISE_ID,
  Screen.ExerciseCreate.NO_EXERCISE_ID)` (по аналогии с `entryId` →
  `EntryCreateViewModel`)

#### Scenario: Bottom navigation скрыта на ExerciseCreate

- **WHEN** активный route is `Screen.ExerciseCreate.route`
- **THEN** нижний бар навигации скрыт (контракт — `BottomTab`-бар не
  отображается; реализация в `RootScreen` оставлена на усмотрение
  разработчика — конкретное имя локального флага/переменной не
  фиксируется)
- **AND** активный экран — `ExerciseCreateScreen` (см. capability
  `exercise-create-screen`)
### Requirement: ArchivedExercises не участвует в нижней навигации

`Screen.ArchivedExercises : Screen(route = "archived_exercises")` —
паттерн `Screen.Appearance`: не-tab экран, доступный через
навигацию с `ExercisesScreen` (тап кнопки архива в `TopAppBar`).
Нижняя навигация SHALL быть скрыта при активном маршруте
`Screen.ArchivedExercises.route`; правок в `RootScreen` для скрытия бара
не требуется.

#### Scenario: Bottom navigation скрыта на ArchivedExercises

- **WHEN** активный route is `Screen.ArchivedExercises.route`
- **THEN** нижний бар навигации скрыт (контракт — `BottomTab`-бар не
  отображается; реализация в `RootScreen` оставлена на усмотрение
  разработчика — конкретное имя локального флага/переменной не
  фиксируется)
- **AND** активный экран — `ArchivedExercisesScreen` (см. capability
  `archived-exercises-screen`)
- **AND** паттерн по образцу `Screen.Appearance` (см. Scenario «Bottom
  navigation скрыта на ExerciseCreate» и архивный
  `2026-08-26-feature-appearance-screen/design.md`); контракт:
  `shouldShowBottomBar = currentRoute in tabs.map { it.route }` —
  `archived_exercises` НЕ в списке → бар скрыт

### Requirement: Маршруты экрана обзора и его настроек

`Screen.Overview : Screen(route = "overview")` и
`Screen.OverviewSettings : Screen(route = "overview_settings")` —
нетабовые маршруты по паттерну `Screen.Appearance`: без аргументов, без
UI-метаданных. Оба маршрута SHALL быть зарегистрированы в `NavHost`
`RootScreen`; `Overview` открывается с главного экрана, `OverviewSettings`
— с экрана обзора; системный Back возвращает на предыдущий экран. Нижняя
панель навигации SHALL быть скрыта на обоих маршрутах.

#### Scenario: Регистрация и переход

- **WHEN** пользователь нажимает кнопку обзора на главном экране
- **THEN** `NavHost` навигирует на `Screen.Overview.route` и `screenForRoute` отдаёт `AppScreen.OverviewScreen`
- **AND** `Overview` открывается с главного экрана (кнопка обзора в
  `TopAppBar`), `OverviewSettings` — с экрана обзора (кнопка настроек)

#### Scenario: Bottom navigation скрыта на экранах обзора

- **WHEN** активен маршрут `overview` или `overview_settings`
- **THEN** нижняя панель навигации не отображается
- **AND** контент экрана использует освободившееся место без двойных отступов
- **AND** контракт — `shouldShowBottomBar = currentRoute in tabs.map {
  it.route }`: `overview` и `overview_settings` не входят в список табов,
  правок `RootScreen` для скрытия не требуется

#### Scenario: Переход к настройкам обзора и возврат

- **WHEN** на экране обзора нажимается кнопка настроек, затем системный Back
- **THEN** открывается `Screen.OverviewSettings.route`, затем Back возвращает на экран обзора

#### Scenario: Аналитика экранов обзора

- **WHEN** `screenForRoute` вычисляется для маршрутов обзора
- **THEN** маршруты отображаются на значения `AppScreen.OverviewScreen` и
  `AppScreen.OverviewSettingsScreen` для аналитики просмотра экранов
- **AND** `Screen` остаётся единственным источником строк маршрутов

### Requirement: CategoryCreate object added to sealed Screen

`Screen.CategoryCreate` SHALL быть `object CategoryCreate : Screen(route =
"category_create?categoryId={categoryId}")` с query-параметром
`categoryId` — паттерн `Screen.ExerciseCreate`. Объект SHALL содержать
константу `ARG_CATEGORY_ID`, `NO_CATEGORY_ID`, фабрику маршрута
`createRoute(...)` и `arguments`; create-режим использует фабрику маршрута
без параметра. Регистрация в `NavHost` `RootScreen` —
`composable(Screen.CategoryCreate.route, arguments =
Screen.CategoryCreate.arguments) { ... }`.

#### Scenario: Константы и аргументы объекта CategoryCreate

- **WHEN** объявляется `Screen.CategoryCreate`
- **THEN** он содержит `const val ARG_CATEGORY_ID: String = "categoryId"`,
  `const val NO_CATEGORY_ID: Long = -1L`, фабрику маршрута
  `fun createRoute(categoryId: Long = NO_CATEGORY_ID) =
  "category_create?$ARG_CATEGORY_ID=$categoryId"` и
  `val arguments = listOf(navArgument(ARG_CATEGORY_ID) { type =
  NavType.LongType; defaultValue = NO_CATEGORY_ID })`

#### Scenario: CategoryCreate object added to sealed Screen

- **WHEN** `Screen.CategoryCreate` is referenced
- **THEN** `Screen.CategoryCreate.route ==
  "category_create?categoryId={categoryId}"`
- **AND** `Screen.CategoryCreate` declared as `object` inside sealed
  `Screen`
- **AND** `Screen` остаётся единственным источником истины для строк
  навигационных маршрутов

#### Scenario: Аналитика маршрута CategoryCreate

- **WHEN** `screenForRoute` вычисляется для `category_create`
- **THEN** маршрут отображается на значение
  `AppScreen.CategoryCreateScreen` для аналитики просмотра экранов

#### Scenario: Фабрика маршрута с categoryId

- **WHEN** `Screen.CategoryCreate.createRoute(3)` вычислен
- **THEN** результат `"category_create?categoryId=3"`
- **AND** `Screen.CategoryCreate.NO_CATEGORY_ID == -1L`

#### Scenario: NavHost registers CategoryCreate destination

- **WHEN** `RootScreen` is composed
- **THEN** `NavHost` has a `composable(Screen.CategoryCreate.route,
  arguments = ...) { ... }` destination рядом с `ExerciseCreate`
- **AND** `categoryId` из аргументов backStackEntry передаётся в фабрику
  `CategoryCreateViewModel`
- **AND** значение `categoryId` читается из
  `backStackEntry.arguments?.getLong(ARG_CATEGORY_ID,
  Screen.CategoryCreate.NO_CATEGORY_ID)`

#### Scenario: Bottom navigation скрыта на CategoryCreate

- **WHEN** активный route is `Screen.CategoryCreate.route`
- **THEN** нижний бар навигации скрыт
- **AND** активный экран — `CategoryCreateScreen` (см. capability
  `category-create-screen`)
- **AND** контракт — `shouldShowBottomBar = currentRoute in tabs.map {
  it.route }`: `category_create` не входит в список, правок `RootScreen`
  для скрытия бара не требуется

### Requirement: EntryDetail object added to sealed Screen

`Screen.EntryDetail` SHALL быть
`object EntryDetail : Screen(route = "entry_detail/{entryId}")` с
обязательным path-аргументом `entryId` (`NavType.LongType`, без
`defaultValue`) — паттерн JetpackDays `Screen.ItemDetail`, в отличие от
query-аргументов `EntryCreate`/`ExerciseCreate` (у деталей нет
create-режима). Объект SHALL содержать `ARG_ENTRY_ID` и
`createRoute(entryId: Long)`; маршрут без id SHALL NOT матчиться;
`Screen` остаётся единственным источником истины маршрутов.

#### Scenario: Константы и фабрика маршрута

- **WHEN** объявляется `Screen.EntryDetail`
- **THEN** он содержит `const val ARG_ENTRY_ID: String = "entryId"`,
  фабрику маршрута
  `fun createRoute(entryId: Long): String = "entry_detail/$entryId"` и
  `val arguments = listOf(navArgument(ARG_ENTRY_ID) { type =
  NavType.LongType })` — без `defaultValue`
- **AND** `Screen.EntryDetail` declared as `object` inside sealed
  `Screen`

#### Scenario: Фабрика маршрута с entryId

- **WHEN** `Screen.EntryDetail.createRoute(7)` вычислен
- **THEN** результат `"entry_detail/7"`

#### Scenario: Маршрут без аргумента не матчится

- **WHEN** выполняется попытка навигации на `"entry_detail"` без аргумента
- **THEN** маршрут не матчится: `entryId` — обязательный path-аргумент без
  `defaultValue`

#### Scenario: NavHost registers EntryDetail destination

- **WHEN** `RootScreen` is composed
- **THEN** `NavHost` has a
  `composable(Screen.EntryDetail.route, arguments = ...) { ... }`
  destination рядом с `EntryCreate`
- **AND** `entryId` из аргументов backStackEntry передаётся в фабрику
  `EntryDetailViewModel`
- **AND** экран открывается переходом с главного экрана (тап по строке
  или пункт «Открыть» меню), системный Back возвращает на главный экран

#### Scenario: Аналитика маршрута EntryDetail

- **WHEN** `screenForRoute` вычисляется для `entry_detail/{entryId}`
- **THEN** маршрут отображается на значение
  `AppScreen.EntryDetailScreen` для аналитики просмотра экранов

#### Scenario: Bottom navigation скрыта на EntryDetail

- **WHEN** активный route is `Screen.EntryDetail.route`
- **THEN** нижний бар навигации скрыт (контракт — `BottomTab`-бар не
  отображается; реализация в `RootScreen` оставлена на усмотрение
  разработчика — конкретное имя локального флага/переменной не фиксируется)
- **AND** активный экран — детальный экран записи (см. capability
  `workout-entry-detail-screen`)
- **AND** контракт — `shouldShowBottomBar = currentRoute in tabs.map {
  it.route }`: `entry_detail` не входит в список, правок `RootScreen`
  для скрытия бара не требуется

### Requirement: ExerciseDetail object added to sealed Screen

`Screen.ExerciseDetail` SHALL быть
`object ExerciseDetail : Screen(route = "exercise_detail/{exerciseId}")`
с обязательным path-аргументом `exerciseId` (`NavType.LongType`, без
`defaultValue`) — паттерн `Screen.EntryDetail`, в отличие от
query-аргументов `EntryCreate`/`ExerciseCreate` (у просмотра нет
create-режима). Объект SHALL содержать `ARG_EXERCISE_ID` и
`createRoute(exerciseId: Long)`; маршрут без id SHALL NOT матчиться;
`Screen` остаётся единственным источником истины маршрутов.

#### Scenario: Константы и фабрика маршрута

- **WHEN** объявляется `Screen.ExerciseDetail`
- **THEN** он содержит `const val ARG_EXERCISE_ID: String =
  "exerciseId"`, фабрику маршрута
  `fun createRoute(exerciseId: Long): String = "exercise_detail/$exerciseId"`
  и `val arguments = listOf(navArgument(ARG_EXERCISE_ID) { type =
  NavType.LongType })` — без `defaultValue`
- **AND** `Screen.ExerciseDetail` declared as `object` inside sealed
  `Screen`

#### Scenario: Фабрика маршрута с exerciseId

- **WHEN** `Screen.ExerciseDetail.createRoute(7)` вычислен
- **THEN** результат `"exercise_detail/7"`

#### Scenario: Маршрут без аргумента не матчится

- **WHEN** выполняется попытка навигации на `"exercise_detail"` без
  аргумента
- **THEN** маршрут не матчится: `exerciseId` — обязательный
  path-аргумент без `defaultValue`

#### Scenario: NavHost registers ExerciseDetail destination

- **WHEN** `RootScreen` is composed
- **THEN** `NavHost` has a
  `composable(Screen.ExerciseDetail.route, arguments = ...) { ... }`
  destination рядом с `EntryDetail`
- **AND** `exerciseId` из аргументов backStackEntry передаётся в фабрику
  `ExerciseDetailViewModel`
- **AND** экран открывается переходом с вкладки упражнений (тап по
  строке каталога), системный Back возвращает на список

#### Scenario: Аналитика маршрута ExerciseDetail

- **WHEN** `screenForRoute` вычисляется для `exercise_detail/{exerciseId}`
- **THEN** маршрут отображается на значение
  `AppScreen.ExerciseDetailScreen` для аналитики просмотра экранов

#### Scenario: Bottom navigation скрыта на ExerciseDetail

- **WHEN** активный route is `Screen.ExerciseDetail.route`
- **THEN** нижний бар навигации скрыт (контракт — `BottomTab`-бар не
  отображается; реализация в `RootScreen` оставлена на усмотрение
  разработчика — конкретное имя локального флага/переменной не
  фиксируется)
- **AND** активный экран — экран просмотра упражнения (см. capability
  `exercise-detail-screen`)
- **AND** контракт — `shouldShowBottomBar = currentRoute in tabs.map {
  it.route }`: `exercise_detail` не входит в список, правок
  `RootScreen` для скрытия бара не требуется

### Requirement: ExercisePicker object added to sealed Screen

`Screen.ExercisePicker` SHALL быть `object ExercisePicker :
Screen(route = "exercise_picker")` — без аргументов, паттерн
`Screen.ArchivedExercises`. Экран открывается с экрана записи (поле
«Упражнение», capability `exercise-picker-screen`); `routeToScreen`
отображает маршрут на новый элемент `AppScreen.ExercisePickerScreen`;
нижняя навигация скрыта контрактом `shouldShowBottomBar`. `Screen`
остаётся единственным источником истины маршрутов.

#### Scenario: ExercisePicker object added to sealed Screen

- **WHEN** `Screen.ExercisePicker` is referenced
- **THEN** `Screen.ExercisePicker.route == "exercise_picker"`
- **AND** `Screen.ExercisePicker` declared as `object` inside sealed
  `Screen`, без аргументов и UI-метаданных — паттерн
  `Screen.ArchivedExercises`

#### Scenario: NavHost registers ExercisePicker destination

- **WHEN** `RootScreen` is composed
- **THEN** `NavHost` has a
  `composable(Screen.ExercisePicker.route) { ... }` destination рядом
  с `EntryCreate`
- **AND** экран открывается переходом с экрана записи (тап по полю
  «Упражнение»), системный Back возвращает на предыдущий экран стека

#### Scenario: Аналитика маршрута ExercisePicker

- **WHEN** `screenForRoute` вычисляется для `exercise_picker`
- **THEN** маршрут отображается на значение
  `AppScreen.ExercisePickerScreen` для аналитики просмотра экранов
- **AND** wire-значение нового элемента `AppScreen` стабильно

#### Scenario: Bottom navigation скрыта на ExercisePicker

- **WHEN** активный route is `Screen.ExercisePicker.route`
- **THEN** нижний бар навигации скрыт
- **AND** активный экран — экран выбора упражнения (см. capability
  `exercise-picker-screen`)
- **AND** контракт — `shouldShowBottomBar = currentRoute in tabs.map {
  it.route }`: `exercise_picker` не входит в список, правок
  `RootScreen` для скрытия бара не требуется
