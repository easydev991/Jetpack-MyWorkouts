# Design

## Context

Экран деталей записи (`entrydetail/`) — утверждённый канон read-only
экрана с «Изменить»/«Удалить» в навбаре: sealed interface
`Loading`/`Success`/`Error`, internal Content с state data class,
трёхшаговое удаление (`requestDelete`/`confirmDelete(onDeleted)`/
`cancelDelete`), реактивный поток репозитория по id
(`repository.entryById`). Логика удаления списка упражнений
(`ExercisesViewModel`): пре-чек связанных записей
(`exerciseIdsWithLinkedEntries`) → снекбар без алерта, алерт
подтверждения, типизированные ошибки (`DeleteExerciseError` —
allowlist sealed class, потребляется Swift-стороной) + guard «последнее
активное». Утверждённый черновик контента —
`app/.../ui/screens/exercisedetail/ExerciseDetailContentDrafts.kt`
(вариант «По центру», отрендерен владельцем, обе темы). Спека
аналитики как capability отсутствует — только enum-ы обеих платформ.

## Goals / Non-Goals

**Goals:**

- Полный паритет Android/iOS экрана просмотра упражнения.
- Переиспользование канонов: паттерн деталей записи (UI-структура,
  удаление), логика и тексты ошибок удаления списка, `categoryLabel`,
  ресурсы диалога удаления.
- Замена черновика чистовой версткой 1:1 (файл черновика удаляется).

**Non-Goals:**

- Статистика/история рекордов упражнения (будущий
  `record-history-screen`).
- Архивация с экрана просмотра, действия над категориями, экран
  «Архив», редактирование стандартных упражнений.
- Изменения `:shared` (новых DAO-запросов и методов репозитория нет).

## Decisions

**D1 — Платформы и паритет** (владелец, 12.12.2026): Android + iOS в
одном change; тап по строке каталога любого типа открывает просмотр.
Альтернатива «только Android» отклонена — расхождение платформ.

**D2 — Контент: утверждённый черновик «По центру»** (владелец,
12.12.2026): паритет деталей записи — по центру, без Card: иконка
(`ExerciseIcon`, без tint, `contentDescription = null`), название
(`titleLarge`), категория (`headlineMedium`, `primary`) через
`categoryLabel` (единая точка локализации `ui/util` — стандартная →
ресурс, кастомная → как есть), тип измерения (`bodyMedium`,
`onSurfaceVariant`, ресурсы `exercise_measured_by_*`), комментарий в
тональном блоке (`surfaceContainerHigh`, скругление 12dp). Пустой
комментарий/неизвестная иконка — слоты не резервируются. Чистовая
версия — `ExerciseDetailScreenContent` в новом
`ui/screens/exercisedetail/ExerciseDetailScreen.kt`; черновик-файл
(`ExerciseDetailContentDrafts.kt`, включая renderer и фикстуру)
удаляется полностью, превью переносятся на чистовой Content (Light/
Dark пары, `locale = "ru"`; состояния: полный Success, Success без
комментария, стандартное без действий, Error).

**D3 — Заголовок и «не найдено»**: статичный заголовок «Упражнение» /
"Exercise" (`exercise_detail_title`) — паритет «Детали записи» (там
статичный заголовок, не имя объекта); новый ресурс
`exercise_detail_not_found` («Упражнение не найдено» /
"Exercise not found"). Альтернатива «имя упражнения в заголовке»
отклонена — дублирует контент.

**D4 — Данные: реактивный фильтр каталога** (изменений `:shared` нет):
`ExerciseDetailViewModel(repository, analyticsProvider, crashReporter,
exerciseId)` строит `uiState` из `repository.exercises("")` c
`map { it.find { id } }` → `Success(data)` / `Error` (`null` — не
найдено, включая «заархивировано извне» — поток содержит только
активные), `stateIn(viewModelScope, WhileSubscribed(
defaultSubscriptionTimeoutMs()), Loading)` — зеркально
`EntryDetailViewModel` с его `entryById`. Альтернатива «новый
DAO-поток `exerciseById`» отвергнута: новый API репозитория ради
одного экрана каталога ~20 строк; при росте каталога — вынести в DAO
(зафиксировано как путь эволюции). `Success` несёт `Exercise`
(поля модели: name, category name-key, measuredBy, comment,
iconNumber, isCustom). Content — internal composable + state data
class (тесты/превью без VM), паттерн `EntryDetailScreenContent`.

**D5 — Навбар по типу** (владелец, 12.12.2026): back — всегда;
«Изменить» и «Удалить» — только `isCustom == true` и `Success`
(иконки/канон — как на деталях записи; a11y — реюз
`entry_list_menu_edit`/`entry_list_menu_delete`). Стандартное — без
действий: зеркалит контекстное меню (стандартному доступна только
архивация; «Изменить» и «Удалить» для него запрещены дизайном —
кнопка-ловушка с гарантированным снекбаром ошибки не нужна).
`Loading`/`Error` — без действий.

**D6 — Удаление: трёхшаговый паттерн + пре-чек списка**: VM
подписывается на `repository.exerciseIdsWithLinkedEntries()`;
`requestDelete()` при наличии записей выставляет one-shot
`deleteError = HasLinkedEntries` (снекбар, без алерта), иначе
`pendingDelete = true`. Алерт — переиспользование `ExerciseConfirmDialog`
с ключами `exercise_delete_dialog_*`: компонент уже `internal` в
`ExercisesScreen.kt:941` — в Kotlin `internal` означает видимость в
пределах модуля, поэтому из нового пакета `ui.screens.exercisedetail`
он доступен без изменения видимости.
`confirmDelete(onDeleted)` → `repository.deleteExercise(id)`: успех —
`onDeleted()` (навигация назад; каталог обновляется реактивно у
списка); failure — маппинг идентичен `ExercisesViewModel`
(`LinkedEntriesDeletionException` → `HasLinkedEntries`,
`StandardExerciseDeletionException` → `StandardExercise`, guard
последнего активного и прочее — как в списке, включая логирование
`Log.e`/crashReporter). Тексты снекбаров — общий для списка и
просмотра маппер: если сейчас он приватен в `ExercisesScreen` —
вынести в `ui/util` (рефакторинг без изменения поведения, существующие
unit-тесты маппинга остаются зелёными); копия `when` в новом VM не
делается. Снекбар one-shot: `onErrorShown()` сбрасывает `deleteError`.

**D7 — Аналитика**: `AppScreen.ExerciseDetailScreen` (PascalCase
wire-значение, спека «Событийная модель аналитики») в
`analytics/AnalyticsEvent.kt` и `Services/Telemetry/AnalyticsEvent.swift`;
`UserActionType.OPEN_EXERCISE_DETAIL` (UPPER_SNAKE) — лог на тапе
строки списка (точка лога — там же, где действия списка логируют
открытие экранов); breadcrumbs `ScreenView` — через `screenForRoute`
в `RootScreen.kt` (маршрут-шаблон с placeholder → новый элемент
`AppScreen`). Действия «Изменить»/«Удалить» — существующие
`EDIT`/`DELETE` (лог на действии, паттерн `EntryDetailViewModel`).

**D8 — iOS**: `ExerciseDetailScreen.swift` рядом со списком
(`Screens/Exercises/`), `ExerciseDetailViewModel` (`@Observable`,
constructor-injection, `ReactiveFlowCollector` для реактивных потоков
SharedKit — пре-чек и каталог-фильтр), push через `RouteContainers`
(`RootView` подключает колбэк тапа); системная навигация назад
(скрытие back запрещено). Тап — новый nil-колбэк
`onOpenExercise` в `ExerciseListItemRow`: на вкладке каталога —
навигация, на «Архиве» — `nil` (строки остаются некликабельными);
свайпы не трогаются. `onOpenExercise` — контрактное имя тапа уровня
спеки: на iOS это колбэк строки, на Android строка получает
`onClick: (() -> Unit)? = null`, а `onOpenExercise: (Long) -> Unit` —
колбэк списка `ExercisesScreen` (задачи 2.4/3.4).
Факт реализации (Android): строка не менялась — тап подключён через
уже существующий gesture-handler `ContextMenuList.onTap` в
`ExercisesScreen` (один обработчик на тап + long-press меню;
поведение идентично спеке). Алерт — реюз
confirmationDialog с
`.exerciseDeleteDialog*`; снекбар — one-shot паттерн списка
(`snackbarText`, 3 с). Swift-типы `:shared` не меняются.

**D9 — Тесты**: unit VM — TDD (сначала падающие тесты): Android JVM
(Fake-репозиторий по `kotlin-testing`): Loading→Success/Error,
пре-чек (есть записи → `deleteError` без pending; нет → pending),
confirm успех (`onDeleted` ровно раз) / failure-маппинг / one-shot
сброс, cancel; iOS — Swift Testing (зеркало, фикстуры
`SwiftUI-MyWorkoutsTests`). Инструментальные/UI: тап строки → маршрут
(долгое нажатие — по-прежнему меню), навбар по типу (стандартное —
без кнопок), удаление из просмотра (пре-чек снекбар, алерт, confirm →
назад), возврат с актуальными данными после edit.

## Risks / Trade-offs

- [Фильтр полного каталога на экране одного упражнения — эмиссии при
  любом изменении каталога] → каталог мал, map-дёшев; путь эволюции в
  DAO-поток `exerciseById` зафиксирован (D4).
- [Дублирование логики удаления списка в новом VM] → общий маппер
  текстов + идентичный трёхшаговый паттерн; unit-тесты пре-чека и
  маппинга переиспользуют сценарии списка (D6).
- [Регрессия «Архива» от нового тапа на переиспользуемой строке] →
  nil-колбэк в архиве + UI-тест некликабельности (D8).
- [Забытый временный черновик] → явная задача удаления с проверкой
  `rg ExerciseDetailDraft` → 0 ссылок.
- [xcstrings-ключи без использования — гейт дрейфа красит коммит] →
  ключи добавляются в том же коммите, что и первое использование (D8,
  конвенция ios-localization).

## Migration Plan

Без миграций: БД не меняется (`version = 4` стабилен), новые строки
только добавляются. Откат — реверс коммитов change'а.

## Open Questions

Нет: решения владельца зафиксированы 12.12.2026 (обе платформы;
контент — черновик «По центру»; стандартное — без кнопок в навбаре).
