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

## ADDED Requirements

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
