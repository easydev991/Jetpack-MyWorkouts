# Proposal

## Why

Возврат из архива на iOS выполняется долгим нажатием (contextMenu с
единственным пунктом «Вернуть») — после change'а `list-swipe-actions` это
последний long-press-жест над строками списков iOS; нативный идиоматичный
жест SwiftUI — свайп-действия, как в каталоге и на главном экране.

## What Changes

- iOS: long-press меню строк архива (упражнения и категории) заменено
  нативным свайпом `.swipeActions`: свайп справа налево (trailing)
  показывает единственную кнопку «Вернуть» (`allowsFullSwipe: false`),
  без destructive-роли и tint — системный стандарт swipe-кнопки; возврат
  из архива — положительное обратимое действие (конвенция кнопки
  «Архивировать» из `list-swipe-actions`).
- iOS: кнопка «Вернуть» добавлена в `SwipeActionButtons.swift` по образцу
  существующих свайп-кнопок; локализация переиспользует существующую
  строку `String(localized: .exerciseListMenuUnarchive)` (ключ каталога
  `exercise_list_menu_unarchive`) — новых строк каталога нет.
- iOS: a11y-идентификатор кнопки — `restoreButton` (по образцу
  `editButton`/`deleteButton`/`archiveButton`); accessibility-действие
  «Открыть меню» исчезает вместе с contextMenu (Android-специфичное
  Compose-действие не затронуто).
- Android не меняется: long-press меню «Вернуть» строк архива сохраняется
  как есть.
- Регрессия HEAD: восстановление потерянной строки объявления
  `struct SwipeArchiveButton: View {` в `SwipeActionButtons.swift`
  (файл в текущем HEAD не компилируется; строка потеряна при правке
  «убрал destructive-стиль» в `list-swipe-actions`).

## Capabilities

### New Capabilities

<!-- нет -->

### Modified Capabilities

- `archived-exercises-screen`: требование «Long-press меню «Вернуть» для
  архивных строк» и long-press-часть требования «Вкладка «Категории»
  в архиве» уточняются платформой Android; новое требование iOS-свайпов
  строк архива (упражнения и категории) вместо long-press меню.

## Impact

- iOS: `ArchivedExercisesScreen.swift` (два `contextMenu` →
  `.swipeActions`), `SwipeActionButtons.swift` (восстановление
  `SwipeArchiveButton` + новая кнопка «Вернуть»), UI-тесты
  (`testArchiveThenRestoreExercise` — реориентация на свайп; новый тест
  состава свайпа архива).
- Android: без функциональных изменений (сопутствующий перенос двух
  `ENTRY_MENU_*_TEST_TAG`-констант с KDoc-фиксом в `MainScreen.kt` — чистое
  перемещение деклараций; строковые ресурсы и тесты не затрагиваются).
- Новых зависимостей нет; скриншоты маркетплейса не затронуты (экран
  архива в capture-сценах fastlane отсутствует — сверено).
- Локализация: новых ключей нет (reuse `.exerciseListMenuUnarchive`).
