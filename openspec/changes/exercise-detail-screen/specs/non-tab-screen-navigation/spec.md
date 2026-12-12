# Spec Delta

## MODIFIED Requirements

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
  `Screen.ExerciseDetail.route` as the registered destinations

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

## ADDED Requirements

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
