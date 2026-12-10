# Design

## Context

Экран «Архив» (iOS, `ArchivedExercisesScreen.swift`) — два списка
(упражнения/категории), у строк `.contextMenu` с единственной кнопкой
«Вернуть» (переиспользует ключ `.exerciseListMenuUnarchive`, символ
`tray.and.arrow.up`, колбэки `onUnarchiveExercise(id)` /
`onUnarchiveCategory(id)`). Change `list-swipe-actions` уже перевёл
главный экран и каталог на нативные `.swipeActions` с кнопками из
`Utilities/SwipeActionButtons.swift` (`SwipeEditButton`,
`SwipeDeleteButton`, `SwipeArchiveButton`, обёртка `CatalogSwipeRow`).

Известная регрессия HEAD: в `SwipeActionButtons.swift` потеряна строка
объявления `struct SwipeArchiveButton: View {` (при сквош-правке
«убрал destructive-стиль» удалена вместе с `role: .destructive`) —
в списке остались только свойства, ссылки в `#Preview` и
`CatalogSwipeRow` висят; iOS-таргет не собирается. Восстановление —
задача 1.1 этого change'а (файл и так в диффе).

## Goals / Non-Goals

- Goals: идиоматичный свайп-возврат из архива на iOS; унификация жеста
  со свайпами `list-swipe-actions`; покрытие UI-тестами.
- Non-Goals: Android не меняется; состав каталога `CatalogSwipeRow` не
  переиспользуется; новых строк локализации и a11y-действий нет;
  подтверждение возврата не вводится (его и сейчас нет).

## Decisions

### D1. A11y-идентификатор кнопки — `restoreButton`

По образцу `editButton`/`deleteButton`/`archiveButton` — глагольное имя
действия (не `unarchiveButton`): последовательность с существующей
четвёркой и с заголовком кнопки «Вернуть».

### D2. Новая кнопка `SwipeRestoreButton`, не параметризация существующих

Вариант «параметризовать существующие кнопки заголовком и символом»
отклонён: символ и a11y-id у трёх существующих кнопок фиксированы
прямым соответствием действию; параметризация всех трёх ради четвёртой
не окупается. Новая структура копирует форму `SwipeArchiveButton`
(`title: String`, `action`, `Button(title,
systemImage: "tray.and.arrow.up")`, `.accessibilityIdentifier("restoreButton")`,
свой `#Preview`). Альтернатива «reuse `CatalogSwipeRow`» отклонена:
там conditional-состав (isCustom/isLastActive, два ребра), в архиве
всегда ровно одна кнопка без условий.

### D3. Свайп подключается прямо в `ArchivedExercisesScreenContent`

`.swipeActions(edge: .trailing, allowsFullSwipe: false)` на строке в
`exercisesList` и `categoriesList` вместо `.contextMenu` — по одной
строке-модификатору с `SwipeRestoreButton`. Обёртка-композиция (аналог
`CatalogSwipeRow`) не нужна: состав фиксирован, условий видимости нет
(пункт меню в архиве и сейчас показывается всегда). Колбэки
`onUnarchiveExercise`/`onUnarchiveCategory` и `ExerciseListItemRow`/
`CategoryListItemRow` не меняются.

### D4. A11y-действие «Открыть меню» на iOS исчезает

Действие существует только на Android (Compose custom accessibility
action, строки `strings.xml` не трогаются). На iOS оно предоставлялось
`contextMenu` системно и уходит вместе с ним; замена VoiceOver-пользователям
не добавляется — свайп-кнопка доступна скринридеру по раскрытии (как
в каталоге после `list-swipe-actions`). Спека это фиксирует сценариями
ADDED-требования.

### D5. Локализация — reuse ключа, без новых строк

Кнопка берёт `String(localized: .exerciseListMenuUnarchive)` — тот же
ключ, что у текущего пункта меню; `Localizable.xcstrings` не меняется.

### D6. UI-тесты — реориентация + новый состав

`testArchiveThenRestoreExercise` (секция возврата из архива): блок
`archivedRow.press(forDuration: 1.1)` + тап по `app.buttons["Вернуть"]`
меняется на `revealSwipe(archivedRow, edge: .trailing, expecting:
"restoreButton", in: app)` + тап по найденной кнопке. Новый тест состава
свайпа архива — по образцу `testExerciseRowSwipeComposition`: кнопка по
a11y-id, после long-press кнопка «Вернуть»/меню не появляется. Правится
и шапочный комментарий файла (упоминание «long-press меню архива»).

## Risks / Trade-offs

- [Swipe-цель строки на iOS — `ExerciseListItemRow`, у неё в каталоге
  уже есть свои `.swipeActions` из `CatalogSwipeRow`] → в архиве
  `ExerciseListItemRow` используется напрямую (без `CatalogSwipeRow`),
  конфликтных модификаторов нет; собрать и проверить на симуляторе.
- [Reveal-хелпер `revealSwipe` писался под leading-свайп каталога]
  → edge передаётся параметром, trailing-раскрытие уже покрыто тестами
  главного экрана; при дрейфе — тот же подход `makeHittable`.
- [Регрессия HEAD может скрывать другие потери того же сквоша] → задача
  1.1 закрывает сборку; `make ios-build` + diff коммита `list-swipe-actions`
  просматривается при выполнении.

## Migration Plan

Не применим: данных и схем не касается; откат — реверс коммита.

## Open Questions

Нет.
