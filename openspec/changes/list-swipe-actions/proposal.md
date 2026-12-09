# Proposal

## Why

Пункт «Открыть» в меню записи дублирует тап по строке, который уже открывает
детали записи (capability `workout-entry-detail-screen`) на обеих платформах.
На iOS long-press меню строк — не идиоматичный жест для SwiftUI: список
поддерживает нативные свайпы-действия.

## What Changes

- Убрать пункт «Открыть» из контекстного меню записи: Android — long-press
  `DropdownMenu` главного экрана; iOS — кнопка исчезает вместе с
  `contextMenu` строки (п. 2 ниже). Тап по строке по-прежнему открывает
  детали.
- iOS: long-press меню строк записей заменено нативными свайпами
  (`.swipeActions`): trailing — «Изменить» и «Удалить»; leading не
  используется (у записей нет архивации).
- iOS: long-press меню строк упражнений и категорий заменено свайпами:
  leading — «Архивировать», trailing — «Изменить» и «Удалить»; состав и
  условия показа — по образцу Android long-press меню (тип
  упражнения/категории, «последний активный»).
- Android: long-press меню упражнений/категорий не меняется.
- Удалить строковый ключ `entry_list_menu_view` («Открыть»/Open) на обеих
  платформах.

## Capabilities

### New Capabilities

<!-- нет -->

### Modified Capabilities

- `workouts-main-screen`: состав меню записи без «Открыть» (Android);
  новое требование iOS-свайпов строк записей вместо long-press меню.
- `exercises-screen`: новые требования iOS-свайпов строк упражнений и
  категорий вместо long-press меню (Android long-press меню без изменений).

## Impact

- Android: `MainScreen.kt` (пункт меню), `values/strings.xml` +
  `values-en/strings.xml` (ключ `entry_list_menu_view`); a11y-каналы
  строки записи не меняются. Тесты: `MainScreenTest`,
  `MainScreenEntryNavigationTest`.
- iOS: `MainScreen.swift` (contextMenu → свайпы), `ExercisesScreen.swift`
  (контекст-меню строк упражнений/категорий: `contextMenuIfNotEmpty`,
  `exerciseMenu`/`categoryMenu`, предикаты `isLastActive`),
  `ExerciseListItemRow.swift` + `CategoryListItemRow.swift` (сами
  `.swipeActions`), `Localizable.xcstrings`; компоненты кнопок
  свайпов; UI-тесты.
- Новых зависимостей нет; скриншоты маркетплейса (статичные виды) не
  затронуты.
