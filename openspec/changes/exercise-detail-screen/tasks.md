# Tasks

## 1. Android: ViewModel и состояние (TDD)

- [ ] 1.1 Падающие unit-тесты `ExerciseDetailViewModelTest` (JVM, Fake-репозиторий — канон `kotlin-testing`): Loading до первой эмиссии; Success с упражнением; Error при отсутствии id (удалено/заархивировано извне); реактивное обновление после правки; пре-чек `requestDelete` (есть записи → `deleteError = HasLinkedEntries` без pending; нет записей → pending); `confirmDelete` успех → `onDeleted()` ровно раз; failure → типизированный `deleteError` (Linked/Standard/LastActive/Other) + one-shot сброс через `onErrorShown`; `cancelDelete` снимает pending без репозитория. Verify: `make test-one CLASS=...ExerciseDetailViewModelTest` красный.
- [ ] 1.2 `ExerciseDetailUiState` (`ui/state/`, sealed interface `Loading`/`Success(data)`/`Error`) и `ExerciseDetailViewModel` (`ui/viewmodel/`, паттерн `EntryDetailViewModel`: `repository.exercises("")` → map-фильтр по id → `stateIn(WhileSubscribed(defaultSubscriptionTimeoutMs()))`; пре-чек на `exerciseIdsWithLinkedEntries`; трёхшаговое удаление; логи `EDIT`/`DELETE`; companion `factory`). Verify: тесты 1.1 зелёные (`make test-one`).
- [ ] 1.3 Общий маппер «ошибка удаления → текст снекбара»: если приватен в `ExercisesScreen.kt` — вынести в `ui/util` без изменения поведения списка; копии `when` в новом VM нет. Verify: `make test-one CLASS=...ExercisesViewModelTest` и тесты маппинга зелёные.

## 2. Android: экран, навигация, строка списка

- [ ] 2.1 Замена черновика чистовой версткой: удалить `ExerciseDetailContentDrafts.kt` целиком (renderer и фикстуру не переносить); верстку варианта «По центру» перенести 1:1 в internal `ExerciseDetailScreenContent` (state data class по паттерну `EntryDetailScreenState`) в новом `ui/screens/exercisedetail/ExerciseDetailScreen.kt`; превью Light/Dark (`showBackground`, `locale = "ru"`; состояния: полный Success, Success без комментария, стандартное без действий, Error). Verify: `rg ExerciseDetailDraft` → 0 ссылок; сборка зелёная.
- [ ] 2.2 Экран-обёртка `ExerciseDetailScreen`: `collectAsState` uiState и pendingDelete; TopAppBar (back всегда; «Изменить»/«Удалить» только кастомному в `Success`; a11y — `entry_list_menu_edit`/`entry_list_menu_delete`); алерт — реюз `ExerciseConfirmDialog` с `exercise_delete_dialog_*` (компонент уже `internal` — виден из нового пакета без изменения видимости); снекбар one-shot по `deleteError` (паттерн `ExercisesErrorSnackbar`, `onErrorShown`). Verify: сборка; контент-тесты 2.6.
- [ ] 2.3 Навигация и аналитика: `Screen.ExerciseDetail` (route с `{exerciseId}`, `navArgument`, `createRoute`) в `navigation/Screen.kt`; destination + `ExerciseDetailViewModel.factory(...)` в `NavDestinationsExercises.kt`; `screenForRoute` в `RootScreen.kt` → `AppScreen.ExerciseDetailScreen`; `UserActionType.OPEN_EXERCISE_DETAIL` в `analytics/AnalyticsEvent.kt`. Verify: сборка; тест тапа 2.6 логирует маршрут.
- [ ] 2.4 Тап строки каталога: контракт `ExercisesScreen` (+`onOpenExercise: (Long) -> Unit`, прокидка в state), `ExerciseListItemRow` — новый `onClick: (() -> Unit)? = null` (дефолт null) без конфликта с `detectTapGestures(onLongPress)`; вызов в `ArchivedExercisesScreen` остаётся без колбэка (строки архива некликабельны), `RootScreen` — `navController.navigate(...)` + лог `OPEN_EXERCISE_DETAIL` в точке тапа. Verify: сборка; тесты 2.6.
- [ ] 2.5 Строки ru/en: `exercise_detail_title` («Упражнение» / "Exercise"), `exercise_detail_not_found` («Упражнение не найдено» / "Exercise not found") в `values/` и `values-en/`. Verify: тест локалей 2.6.
- [ ] 2.6 Инструментальные тесты (`app/src/androidTest/`, канон `kotlin-ui-testing`): тап строки кастомного/стандартного → маршрут просмотра (долгое нажатие — по-прежнему меню); тап строки архива не навигирует (переиспользуемая строка на «Архиве» без колбэка); навбар по типу (стандартное — без действий; кастомное — обе кнопки); Error «не найдено» без действий; удаление из просмотра: пре-чек → снекбар без алерта, алерт с именем, confirm-успех → возврат к списку, отмена; локализация заголовка. Verify: точечный прогон затронутых классов `make test-one` — зелёный.

## 3. iOS: ViewModel и экран

- [ ] 3.1 Падающие unit-тесты `ExerciseDetailViewModelTests` (Swift Testing, фикстуры `SwiftUI-MyWorkoutsTests`) — зеркало 1.1: loading/success/error, пре-чек, confirm/cancel, one-shot снекбар. Verify: `RunSomeTests` точечно (destination явно) — красный.
- [ ] 3.2 `ExerciseDetailViewModel` (`@Observable`, constructor-injection, `ReactiveFlowCollector` для потоков SharedKit: каталог-фильтр + пре-чек; delete через SharedKit-репозиторий). Verify: тесты 3.1 зелёные.
- [ ] 3.3 `ExerciseDetailScreen.swift` (`Screens/Exercises/`): верстка варианта «По центру» 1:1, категория через локализацию стандартных ключей (паритет `categoryLabel` — существующий резолв), toolbar (back системный; Edit/Delete только кастомному в success; a11y — существующие ключи), confirmationDialog реюз `.exerciseDeleteDialog*`, one-shot снекбар (паттерн списка), not-found текст; `#Preview` состояний. Verify: `make ios-build` зелёный.
- [ ] 3.4 Навигация и телеметрия: push маршрута с exerciseId через `Screens/Root/RouteContainers.swift` + подключение в `RootView.swift`; тап — nil-колбэк `onOpenExercise` в `ExerciseListItemRow` (`nil` на «Архиве», свайпы не трогаются); `AppScreen.ExerciseDetailScreen` + `OPEN_EXERCISE_DETAIL` в `Services/Telemetry/AnalyticsEvent.swift`. Verify: `make ios-build`; UI-тест 3.5.
- [ ] 3.5 Локализация и тесты: новые ключи заголовка и not-found в `Localizable.xcstrings` — в том же коммите, что и первое использование (гейт дрейфа); UI-тест: тап строки → экран просмотра, стандартное без кнопок, свайпы списка живы; unit-тесты затронутых классов точечно. Verify: `RunSomeTests`/UI-тест точечно — зелёные.

## 4. Финальные гейты

- [ ] 4.1 `make format && make lint && make test` — один прогон, один отчёт. Verify: все зелёные.
- [ ] 4.2 `make android-test` на эмуляторе. Verify: отчёт без фейлов.
- [ ] 4.3 `make format-ios`; затем полный `make ios-test` один раз (симуляторы канонические, destination явно). Verify: unit+UI зелёные.
- [ ] 4.4 `openspec validate --strict`. Verify: 0 ошибок/предупреждений.
