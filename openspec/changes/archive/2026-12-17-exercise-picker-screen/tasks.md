# Tasks

## 0. Удаление черновиков

- [x] 0.1 Удалить черновики экрана — заглушки уже закоммичены (52b6b2c
  «Заглушки»): `git rm` четырёх файлов — Android
  `app/src/main/java/com/myworkouts/ui/screens/exercisepicker/ExercisePickerDrafts.kt`,
  `ExercisePickerDraftsPreview.kt`,
  `screenshot-tests/src/main/java/com/myworkouts/screenshots/ExercisePickerDraftsTest.kt`;
  iOS `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Screens/Exercises/ExercisePickerDrafts.swift`;
  плюс удалить неотслеживаемую папку скриншотов `drafts/exercise-picker/`.
  Проверка: файлов нет на диске, после коммита удаления `git status`
  чист, `./gradlew :app:compileGithubDebugKotlin :screenshot-tests:assemble`
  зелёный.

## 1. Источник списка (:shared) и Android ViewModel-логика (TDD)

- [x] 1.0 Падающий androidTest в `RoomWorkoutDataRepositoryTest`:
  кириллический запрос в любом регистре находит упражнение («под» →
  «Подтягивания», «ОТЖ» → «Отжимания») — SQL `LIKE … COLLATE NOCASE`
  сворачивает регистр только для ASCII. Затем `:shared`: из
  `ExerciseDao.observeExercises` убирается LIKE-предикат (остаются
  `is_archived = 0` и `ORDER BY` каталога), сопоставление подстроки —
  Kotlin `name.contains(query, ignoreCase = true)` в
  `RoomWorkoutDataRepository.exercises`; KDoc DAO обновлён (решение
  2026-09-02-workout-data-layer «фильтрация в Kotlin отклонена»
  отменяется для подстроки), `ExerciseDaoTest.search_*` адаптированы.
  Прогон точечный `make test-one CLASS=...` (androidTest); полный гейт —
  `make android-test` (6.2).
- [x] 1.1 Падающий тест `ExercisePickerViewModelTest` (JVM): запрос
  фильтрует по подстроке без учёта регистра, пустой запрос — полный
  каталог, порядок каталога (пользовательские выше, новые раньше),
  новый инстанс = пустой запрос и свежий список. Прогон
  `make test-one CLASS=com.myworkouts.ui.viewmodel.ExercisePickerViewModelTest`
  — тесты падают (класса нет).
- [x] 1.2 `ExercisePickerViewModel` + `ExercisePickerUiState` (data
  class: `query`, `exercises`, `selectedExerciseId`; `flatMapLatest` +
  `WhileSubscribed(defaultSubscriptionTimeoutMs())`, `initialSelectedId`
  в конструкторе) — тесты 1.1 зелёные тем же `test-one`.
- [x] 1.3 Падающие тесты в `ExerciseCreateViewModelTest`: create-save
  вызывает `onSaved` с id вставки, edit-save — с id оригинала; затем
  `save(onSaved: (Long) -> Unit)` (Android: `addExercise` →
  `Result<Long>`, ветвление и `draftOf` без изменений) — тесты зелёные.
- [x] 1.4 Падающие тесты в `EntryCreateViewModelTest`:
  `onExercisePicked(id)` резолвит упражнение через `getExercise` и
  вызывает `onExerciseChange` (в create-режиме предзаполнение из
  истории работает); `null`/failure — поле не меняется; затем
  реализация в `EntryCreateViewModel` — тесты зелёные.
- [x] 1.5 Удалить `EntryCreateUiState.exercises`, derived-опции и
  подписку формы на `exercises(query = "")` (grep-проверка
  потребителей: тесты, превью). Проверка: `make test` зелёный.

## 2. Android: локализация

- [x] 2.1 Android `strings.xml` ru/en: «Создать упражнение», «Ничего
  не найдено», «Поиск», «Очистить», «Выбрано»; заголовок экрана —
  переиспользование `entry_field_exercise` (нового ключа нет).
  Проверка: `make lint` зелёный.

## 3. Android: экран и навигация

- [x] 3.1 `Screen.ExercisePicker` (`object`, route `exercise_picker`,
  ключи `KEY_PICKED_EXERCISE_ID`/`NO_EXERCISE_ID`/`KEY_SELECTED_EXERCISE_ID`
  в объекте),
  элемент `AppScreen.ExercisePickerScreen`, маппинг `routeToScreen`,
  регистрация destination в `entryDestinations` + `routeToScreen`-карта,
  wiring savedStateHandle по design D3 (пикер → форма, форма → пикер,
  создание из пикера через `getBackStackEntry` + `popBackStack` inclusive).
  Проверка: компиляция зелёная, `ConventionGuardTest` (sealed-конвенции)
  зелёный.
- [x] 3.2 `ExercisePickerScreen` (обёртка + `ScreenState` + internal
  Content, паттерн `ArchivedExercisesScreen`): `TopAppBar` (заголовок
  из `entry_field_exercise`, стрелка «Назад», action-«лупа»),
  `LazyColumn` с `key = { it.id }` — строки «иконка + название +
  галочка» (`ExerciseIcon`, a11y по design D10), контурная
  `OutlinedButton` «Создать упражнение» последним элементом. Превью:
  список, поиск с результатами, пустой поиск — светлая + тёмная.
  Проверка: guard `preview_coverage` зелёный.
- [x] 3.3 Полноэкранный поиск: `rememberSearchBarState` +
  `ExpandedFullScreenSearchBar`, не-deprecated перегрузки, при
  непустом результате — результаты и после них та же контурная кнопка
  «Создать упражнение» (сценарий «Кнопка создания доступна в
  результатах поиска»), пустое состояние («Ничего не найдено» + кнопка
  создания) по центру экрана;
  поле упражнения на `EntryCreateScreen` — readOnly-поле-кнопка вместо
  `ExerciseDropdownField` (паттерн `DateField`: кликабельная цель
  поверх, роль кнопки) + замена `ExerciseDropdownFieldPreview`.
  Проверка: `make lint` (Android Lint `warningsAsErrors`) зелёный,
  превью поля рендерятся.
- [x] 3.4 Аналитика: просмотр экрана логируется новым
  `AppScreen.ExercisePickerScreen` (через `routeToScreen`), кнопка
  создания логирует существующий `OPEN_EXERCISE_CREATE`; новых
  user_action нет. Проверка: JVM-тест на события VM/обёртки зелёный.
- [x] 3.5 `ShortcutLaunchEffect`: guard «форма в стеке» через публичный
  `getBackStackEntry(Screen.EntryCreate.route)` в try/catch
  `IllegalArgumentException`, KDoc обновлён (сужение снято). Проверка:
  точечный прогон теста `RootScreenTest` зелёный.
- [x] 3.6 androidTest: сценарии «поле → пикер → выбор → возврат с
  выбранным» и «пикер → создание → сохранение → форма с новым
  упражнением», «назад без выбора не меняет поле»; адаптация
  `EntryCreateScreenTest` (хелпер выбора через новый экран вместо
  `selectDropdownOption`), `EntryEditArchivedExerciseTest` (дельта
  `workout-entry-screen`: архивного исходного нет в списке),
  `EntryListLiveUpdateIntegrationTest`,
  `ScreenshotsTest.selectRepsExercise`. Проверка: `make android-test`
  — один прогон, зелёный.
- [x] 3.7 Кнопка «Создать упражнение» — отступ от нижней грани экрана:
  `navigationBarsPadding` на кнопке-элементе общего списка (паттерн
  «Сохранить» форм — `SaveBottomBar`); экран не-таб, NavigationBar снизу
  скрыт, поэтому горизонтального паттерна insets таб-экранов
  недостаточно. Один фикс закрывает основной список и результаты поиска;
  пустое состояние (кнопка по центру) не тронуто. Проверка:
  `make test-one CLASS=com.myworkouts.ui.screens.exercisepicker.ExercisePickerScreenTest`
  зелёный, `make lint` зелёный.

## 4. Локализация iOS

- [x] 4.1 iOS `Localizable.xcstrings` — два ключа ru/en через
  symbol-ключи и `String(localized:)`: «Создать упражнение» и
  «Выбрано» (design D9: пустой результат, поле поиска и его очистка
  на iOS системные, лупы нет — остальные три ключа заводятся только
  в Android `strings.xml`, задача 2.1). Проверка: сборка iOS
  (`BuildProject`) зелёная, превью экрана в locale ru показывают
  «Упражнение» и «Создать упражнение».

## 5. iOS

Ограничение окружения: параллельно с задачей в Xcode идут другие
проекты — работать ТОЛЬКО с destination «iPhone 11 (iOS 27.0)» через
xcode MCP (BuildProject/RunSomeTests/RenderPreview); НЕ останавливать,
НЕ стирать и никак не трогать другие симуляторы и чужие сессии
(запрещены `simctl shutdown all`, erase и прочие массовые операции;
свой симулятор после работы не гасить). Подключение к Xcode: workspace
identifier получать ОДИН раз через `XcodeOpenWorkspace` с путём
`SwiftUI-MyWorkouts/SwiftUI-MyWorkouts.xcodeproj/project.xcworkspace`
(открытие по самому `.xcodeproj` даёт воркспейс БЕЗ схем и destinations —
не работает) и переиспользовать во всех вызовах; после перепривязки
destination сбрасывается на дефолтный — сразу переключить на «iPhone 11
(27.0)». НЕ поллить `XcodeListWorkspaces` — у владельца в Xcode открыт
другой проект, список от этого не меняется (поллинг в цикле = зависание
шага). Ожидание чего-либо (коммитов, файлов) — поллингом git/файловой
системы, НЕ вызовами Xcode MCP. По завершении iOS-работы —
`XcodeCloseWorkspace`.

- [x] 5.1 Падающие тесты (Swift Testing): `ExercisePickerViewModelTests`
  (фильтрация по подстроке, новый инстанс = сброс, `initialSelectedId`
  для галочки), тест координатора `onPick` →
  `EntryCreateViewModel.onExercisePicked`. Прогон точечный
  (`RunSomeTests`, destination iPhone 11 (iOS 27.0)) — падают.
- [x] 5.2 `ExercisePickCoordinator` (design D4) +
  `EntryCreateViewModel.onExercisePicked` (getExercise →
  onExerciseChange) + `ExerciseCreateViewModel.save(onSaved:)` с id
  (create — дифф каталога `id > maxId`, edit — id оригинала) — тесты
  5.1 и обновлённые `ExerciseCreateViewModelTests` зелёные.
- [x] 5.3 Навигация: `case exercisePicker` в `Route` (+ KDoc про число
  кейсов), `ExercisePickerRouteView` (`LazyRouteVM`, координатор,
  `selectedId`, лог `OPEN_EXERCISE_CREATE` на кнопке создания и
  просмотр экрана в аналитику — паритет Android);
  `ExerciseCreateRouteView`: `fromPicker` по элементу пути под верхним →
  `onPick(id)` + `removeLast(2)`. Проверка: компиляция зелёная.
- [x] 5.4 `ExercisePickerScreen` по D6 и D10 (навык
  `swiftui-specialist`): `List` — `Section` строк («иконка +
  название + галочка») и после неё отдельная `Section` «＋ Создать
  упражнение»; секция строк — только при непустом результате (при
  пустом поиске блок кнопки остаётся верхним);
  `.searchable(placement: .navigationBarDrawer(displayMode: .automatic))`;
  пустой результат — `ContentUnavailableView.search` оверлеем; поле
  упражнения
  на `EntryCreateScreen` открывает экран (a11y-id
  `entry_exercise_picker` сохранён), `NavigationFieldPicker` остаётся
  у «Длительности»/«Категории». Превью: 4 состояния (список, тёмная,
  поиск с результатами, пустой поиск). Проверка: `RenderPreview`
  (destination iPhone 11 (iOS 27.0) явно), `BuildProject` зелёная.
- [x] 5.5 Адаптация тестов: UI-тесты (четыре места
  `entry_exercise_picker`), `ScreenshotsTests` (выбор «Отжимания» через
  новый экран), `EntryCreateViewModelTests` /
  `EntryCreateEditModeViewModelTests`. Проверка: точечные прогоны
  (`RunSomeTests`, destination iPhone 11 (iOS 27.0)) зелёные.

## 6. Гейты

- [x] 6.1 `make format && make lint && make test` — зелёные (detekt
  `maxIssues: 0`).
- [x] 6.2 `make android-test` — один прогон, зелёный.
- [x] 6.3 `make format-ios`; полный `make ios-test` один раз — зелёный.
- [x] 6.4 `openspec validate --strict` — 0 ошибок; PNG маркетплейса не
  перегенерированы (владельцу сообщено: вид поля упражнения на
  скриншотах формы устарел).

## Workflow follow-up

- Архивация change — после ревью-воркфлоу по правилам проекта
  (`openspec-archive-change`, спеки синхронизируются).
- Владельцу при архивации: решить, перегенерировать ли PNG
  маркетплейса (изменился вид поля упражнения на скриншотах формы).
