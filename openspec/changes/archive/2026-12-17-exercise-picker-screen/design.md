# Design

## Context

Продуктовые решения зафиксированы владельцем и отражены в дельтах спек
этого change; design описывает только техническую реализацию.
Раскладка экрана описана в D6 самодостаточно: один блок неархивных
упражнений с галочкой текущего выбора, после него кнопка создания;
поиск — системный для платформы.

Текущее состояние: Android — `ExerciseDropdownField`
(`ExposedDropdownMenuBox`) на форме записи, опции собирает
`EntryCreateViewModel` (активный каталог + архивное исходное); iOS —
`Picker(.navigationLink)` через `NavigationFieldPicker`. Оба экрана
создания упражнения (`ExerciseCreateViewModel` на обеих платформах)
при сохранении теряют id: Android `save(onSaved: () -> Unit)` не
прокидывает `Result<Long>` из `addExercise`, iOS восстанавливает id
диффом каталога (`id > maxId`). `:shared` правится: SQL
`LIKE … COLLATE NOCASE` сворачивает регистр только для ASCII, кириллица
не матчится — сопоставление подстроки переносится в Kotlin-фильтр
репозитория (см. D2).

## Goals / Non-Goals

- Goals: паритет обеих платформ; механизм возврата результата (выбор
  из списка и создание) без route-аргументов; появление сохранённого
  упражнения в списке при следующем открытии экрана выбора; TDD для
  всей новой логики.
- Non-Goals: миграции БД, изменения формата бэкапа, новые
  user_action-события, перегенерация PNG маркетплейса.

## Decisions

### D1. Маршруты и сброс поиска

Android: `object ExercisePicker : Screen(route = "exercise_picker")` —
без аргументов, паттерн `Screen.ArchivedExercises`; регистрация в
`entryDestinations` + `routeToScreen` → `AppScreen.ExercisePickerScreen`.
iOS: `case exercisePicker` в `Route` (поправить KDoc про число кейсов),
destination `ExercisePickerRouteView`.

Сброс запроса при новом открытии достигается жизненным циклом: VM
создаётся в destination-компоузабле/контейнере на каждую запись в стек
(Android — `viewModel(factory = …)` внутри destination-компоузабла: VM
привязан к backstack entry — новая запись стека = новая инстанция,
поворот не пересоздаёт; паттерн `NavDestinationsEntry.kt`; iOS —
`LazyRouteVM` на элемент пути) — новая инстанция = пустой запрос.
Отдельного сброса не нужно.

### D2. Источник списка и подписка

Список и поиск — одна подписка `repository.exercises(query)`
(`is_archived = 0` и порядок каталога — в SQL). Регистронезависимое
сопоставление подстроки — Kotlin-фильтр
`name.contains(query, ignoreCase = true)` в
`RoomWorkoutDataRepository.exercises`: SQL `LIKE … COLLATE NOCASE`
сворачивает регистр только для ASCII (`'Подтягивания' LIKE '%под%'
COLLATE NOCASE` даёт 0 строк; каталог хранит названия с заглавной —
`strings.xml`), а непустой запрос до сих пор нигде не передавался — все
потребители используют `""`. Решение 2026-09-02-workout-data-layer
«фильтрация в Kotlin отклонена» отменяется для сопоставления подстроки:
оно опиралось на несостоятельное предположение о NOCASE; сортировка и
флаг архивации остаются в SQL. KDoc `ExerciseDao` обновляется,
`ExerciseDaoTest.search_*` (сеют кириллицу с заглавной и ожидают
совпадений — по семантике SQLite такие совпадения недостижимы)
адаптируются в задаче 1.0. Android:
`flatMapLatest { repository.exercises(it) }` →
`stateIn(viewModelScope, WhileSubscribed(defaultSubscriptionTimeoutMs()), …)`;
iOS: `ReactiveFlowCollector`-сборщик как в соседних VM.
`ExercisePickerUiState` — data class: `query: String`,
`exercises: List<Exercise>`, `selectedExerciseId: Long?` (галочка).
Клик строки — колбэк экрана (id упражнения), VM выбора не хранит.

### D3. Android: передача результата через savedStateHandle

Прецедентов `savedStateHandle` в `:app` нет — вводим стандартный
механизм Navigation Compose (публичный API), ключи — в объекте
`Screen.ExercisePicker`:

- Пикер → форма: wiring пикера
  `previousBackStackEntry?.savedStateHandle?.set(KEY_PICKED_EXERCISE_ID,
  id)` + `popBackStack()`. Форма (`EntryCreateNavDestination`)
  читает `getStateFlow(KEY, NO_EXERCISE_ID)`; ненулевое значение →
  `viewModel.onExercisePicked(id)`, ключ сбрасывается в `NO_EXERCISE_ID`
  (одноразовость).
- Форма → пикер (текущий выбор для галочки): форма пишет выбранный id в
  свой `savedStateHandle` под отдельным ключом
  `KEY_SELECTED_EXERCISE_ID` — переиспользование
  `KEY_PICKED_EXERCISE_ID` самосработало бы в одноразовом читателе
  формы (`LaunchedEffect(selectedExercise)`); пикер читает
  `previousBackStackEntry?.savedStateHandle` один раз при
  создании VM (`initialSelectedId`) — форма статична, пока пикер сверху.
- Создание из пикера: wiring `ExerciseCreateNavDestination` вычисляет
  `fromPicker` по `previousBackStackEntry?.destination?.route`; в
  `onSaved(id)`: при `fromPicker` — записать id в
  `getBackStackEntry(Screen.EntryCreate.route).savedStateHandle`
  (публичный API) и `popBackStack(Screen.ExercisePicker.route,
  inclusive = true)` (снимает и создание, и пикер), иначе `popBackStack()`.

`onExercisePicked(id)` в `EntryCreateViewModel`: `getExercise(id)` →
успех с ненулевым упражнением → `onExerciseChange(exercise)`
(в create-режиме предзаполнение из истории срабатывает как обычно);
null/failure — поле не меняется.

### D4. iOS: передача результата через координатор

Контейнеры `LazyRouteVM` не держат ссылок на VM друг друга, path-enum
payload не несёт. Вводится маленький класс-координатор, созданный один
раз в `RootView` (`@State`) и переданный в контейнеры:

```swift
final class ExercisePickCoordinator {
    var selectedId: Int64?          // форма → пикер (галочка)
    var onPick: ((Int64) -> Void)?  // пикер/создание → форма
}
```

- `EntryCreateRouteView` в `body` связывает
  `coordinator.onPick = { viewModel.onExercisePicked($0) }` (idempotent
  при ре-рендерах) и поддерживает `coordinator.selectedId` по
  изменению uiState; `onExercisePicked` — как в D3, через
  `getExercise` → `onExerciseChange`.
- Пикер: строка → `onPick(id)` + `path.removeLast()`; кнопка создания →
  `path.append(.exerciseCreate(exerciseId: NO_EXERCISE_ID))`.
- `ExerciseCreateRouteView`: `fromPicker` — чтение элемента пути под
  верхним (`path.wrappedValue.dropLast().last == .exercisePicker`);
  save-колбэк при `fromPicker`: `onPick(id)` + `path.removeLast(2)`,
  иначе `removeLast()`. Запрос пикера сохраняется при возврате — VM
  живёт в `@State` контейнера, пока запись в стеке.

Координатор покрывается юнит-тестом на Swift Testing (связка
onPick → VM). При двух формах в стеке onPick перезаписывается верхней —
пикер открывается только с верхней формы, конфликт недостижим.

### D5. save(onSaved:) передаёт id (обе платформы)

`ExerciseCreateViewModel.save(onSaved: (Long) -> Unit)`: create —
`addExercise(draft).onSuccess { onSaved(it) }` (id вставки, Android;
iOS — `after.first { $0.id > maxId }` из диффа каталога); edit — id
оригинала. Сборка черновика и guard `canSave` не меняются.

### D6. Вёрстка

Android: `Scaffold` с `TopAppBar`
(заголовок — существующий ключ `entry_field_exercise` «Упражнение»,
стрелка «Назад», action-«лупа»), `LazyColumn` с `key = { it.id }`:
строки `ExerciseIcon` (24dp, без tint, `contentDescription = null`) +
название + галочка текущего выбора, последним элементом — контурная
`OutlinedButton` «Создать упражнение» (иконка «+») на всю ширину с
`navigationBarsPadding` (экран не-таб — NavigationBar снизу скрыт, без
отступа кнопка прижимается к нижней грани; паттерн «Сохранить» форм —
`SaveBottomBar`; общий для результатов поиска).
Поиск: `rememberSearchBarState` + `ExpandedFullScreenSearchBar` (M3
1.5.0) — поле с «назад»/очисткой, при непустом результате после
результатов — та же контурная кнопка «Создать упражнение»
(переиспользование строк и кнопки основного списка; сценарий «Кнопка
создания доступна в результатах поиска»), пустое состояние
(«Ничего не найдено» + кнопка) по центру экрана. Использовать только
не-deprecated перегрузки (stateless `DockedSearchBar`, слотовый
`ListItem` — не брать; Android Lint `warningsAsErrors`).
Поле упражнения на форме — readOnly-поле по паттерну `DateField`
(внутренний `BasicTextField` поглощает тапы → кликабельная цель
поверх, a11y-роль кнопки).

iOS: `List` — `Section` строк
(иконка через `ExerciseMenuIcons` + название + галочка) и после неё
отдельная `Section` с `Label("Создать упражнение", systemImage: "plus")`;
секция строк рисуется только при непустом результате — при пустом
поиске блок кнопки остаётся верхним (спека «Пустой результат поиска»),
`ContentUnavailableView.search` — оверлеем поверх списка;
`.searchable(text:placement: .navigationBarDrawer(displayMode:
.automatic))`. Системная back-кнопка (swiftlint не давать скрывать).

### D7. Судьба опций формы

`EntryCreateUiState.exercises` и derived-опции
(`EntryCreateViewModel.derivedState`) больше не нужны: форма не рисует
список, архивное исходное в поле держит `selectedExercise` (дельта
`workout-entry-screen` — «Редактирование записи, упражнение которой в
архиве»).
Удалить поле/опции/подписку формы на `exercises(query = "")`, проверив
grep-ом потребителей (тесты, превью, `ShortcutLaunchEffect` — не
потребитель). Симметрично на iOS (`rederive()`).

### D8. ShortcutLaunchEffect — снятие сужения

Стек «форма → пикер → создание» выпадал из guard'а (текущий +
предыдущий entry). Guard расширяется на весь стек публичным API:
`getBackStackEntry(Screen.EntryCreate.route)` в try/catch
`IllegalArgumentException` — нет исключения ⇒ форма в стеке, шорткат
не открывает её повторно. `currentBackStack` (RestrictedApi) не
используется; KDoc обновляется (сужение снято).

### D9. Аналитика и локализация

`AppScreen.ExercisePickerScreen` — новый элемент (`AnalyticsEvent.kt`
в `:app` `analytics/` и `AnalyticsEvent.swift` в
`Services/Telemetry/`, wire-значение стабильно, переименование
запрещено); маппинг `routeToScreen` / лог в контейнере — паритет.
Кнопка создания логирует существующий `OPEN_EXERCISE_CREATE`; новых
user_action нет. Локализация: заголовок экрана — переиспользование
`entry_field_exercise`; новые ключи ru/en: «Создать упражнение»,
«Ничего не найдено», «Поиск» (placeholder/лупа), contentDescription
«Выбрано» и «Очистить» (очистка поиска, D10). Разбивка по платформам
следует из состава экранов: iOS — только «Создать упражнение» и
«Выбрано» (поле поиска и его очистка системные, лупы нет, пустой
результат — системный `ContentUnavailableView.search`); «Ничего не
найдено», «Поиск», «Очистить» — Android. iOS-ключи —
`String(localized:)` + `Localizable.xcstrings`.

### D10. A11y

TalkBack/VoiceOver: «лупа» — contentDescription «Поиск»; очистка
поиска — «Очистить»; галочка — «Выбрано» (или semantic
`stateDescription` строки); поле упражнения — роль кнопки с полным
лейблом (значение + «Упражнение»); строки списка озвучиваются
названием (иконка без описания).

## Risks / Trade-offs

- [M3 1.5.0 search API экспериментальная] → `@OptIn
  ExperimentalMaterial3Api` (прецеденты в проекте); deprecated
  перегрузки не использовать — lint `warningsAsErrors`.
- [Реактивность галочки пикера на Android — чтение once] → форма не
  редактируема, пока пикер открыт; рассинхрон невозможен.
- [Coordinator onPick — глобальная мутация] → назначение в body
  верхней формы; сценарий двух форм недостижим (пикер пушится только
  с формы).
- [PNG маркетплейса устаревают (поле упражнения меняет вид)] →
  не перегенерировать без команды владельца; сообщить в финале.
- [Экран с длинным списком без секций] → порядок каталога уже
  группирует (пользовательские выше); поиск сокращает скролл.

## Migration Plan

Без данных/бэкапа (только чтение каталога). Откат — revert коммита.

## Open Questions

Нет: продуктовые решения зафиксированы владельцем (см. proposal и
дельты спек), технические — выше.
