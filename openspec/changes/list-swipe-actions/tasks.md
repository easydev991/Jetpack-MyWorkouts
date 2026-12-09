# Tasks

## 1. Android: меню записи без «Открыть»

- [ ] 1.1 Удалить первый `DropdownMenuItem` «Открыть» из `MainScreen.kt`
  (состав остаётся «Изменить» → «Удалить»); удалить ключ
  `entry_list_menu_view` из `values/strings.xml` и
  `values-en/strings.xml`. Проверка: `rg entry_list_menu_view
  app/src/main` — 0 совпадений (в androidTest до обновления тестов
  в п. 1.2 остаётся 7 ссылок на удалённый ключ — тест-набор не
  компилируется до завершения п. 1.2; состав меню проверяется там же,
  упоминания в обоих тест-таргетах финально закрывает п. 4.3).
- [ ] 1.2 Обновить androidTest: `MainScreenTest` (состав меню) и
  `MainScreenEntryNavigationTest` (сценарий пункта «Открыть» → тап по
  строке; a11y-каналы «Открыть меню»/«Показать детали» не меняются).
  Проверка: `make test-one` для обоих классов зелёные — состав меню
  без «Открыть».

## 2. iOS: компоненты кнопок и главный экран

- [ ] 2.1 Создать `Utilities/SwipeActionButtons.swift`:
  `SwipeEditButton`, `SwipeDeleteButton`, `SwipeArchiveButton` по образцу
  SwiftUI-Days (системные иконки pencil/trash/archivebox, destructive-роль
  у удаления и архивации, a11y-идентификаторы `editButton`/
  `deleteButton`/`archiveButton`, `#Preview`). Проверка:
  `make ios-build` зелёный, `rg "<#" — 0.
- [ ] 2.2 Заменить `.contextMenu` строки записи в `MainScreen.swift` на
  `.swipeActions`: trailing «Изменить» + «Удалить», leading не
  используется, `allowsFullSwipe: false` задан явно (дефолт API —
  `true`, полный свайп выполнил бы первое действие); тап-жест открытия деталей
  сохранён. Проверка: `make ios-build` зелёный; `make ios-screenshots`
  проходит, PNG без визуальных изменений (перегенерация не требуется).

## 3. iOS: свайпы упражнений и категорий

- [ ] 3.1 Удалить контекст-меню строки упражнения, подключённое в
  `ExercisesScreen.swift` (`contextMenuIfNotEmpty`, пункты `exerciseMenu`),
  и добавить `.swipeActions` в `ExerciseListItemRow` с условиями по типу
  упражнения и «последнему активному» (те же предикаты `isLastActive`, что
  у текущего меню; алерты — те же колбэки). Проверка: `make ios-build`;
  требование дельты `exercises-screen` «Свайпы строк упражнений
  (iOS)» и его сценарии покрыты UI-тестами (п. 4.2).
- [ ] 3.2 Удалить контекст-меню строки категории из `ExercisesScreen.swift`
  (`contextMenuIfNotEmpty`, пункты `categoryMenu`) и добавить
  `.swipeActions` в `CategoryListItemRow` по образцу п. 3.1. Проверка:
  `make ios-build`; требование «Свайпы строк категорий (iOS)» и его
  сценарии покрыты UI-тестами (п. 4.2).

## 4. Локализация и тесты

- [ ] 4.1 Удалить ключ `entry_list_menu_view` из
  `Localizable.xcstrings`; убедиться, что symbol-ссылка
  `.entryListMenuView` исчезла вместе с использованием в `MainScreen.swift`
  (`rg entryListMenuView SwiftUI-MyWorkouts` — 0). Проверка:
  `make ios-build` зелёный.
- [ ] 4.2 UI-тесты свайпов iOS (launch-аргумент `-uiTest`): главный экран
  (trailing «Изменить»/«Удалить» по a11y-идентификаторам, отсутствие
  long-press меню, тап открывает детали), упражнения/категории (состав по
  типу, «последний активный», алерты). Проверка: точечный прогон новых
  тестов через xcode MCP с явным destination.
- [ ] 4.3 Проверить `ScreenshotsTests.swift` и androidTest на упоминания
  удалённого пункта меню; исправить найденное. Проверка:
  `rg -i "entryListMenuView|entry_list_menu_view"` по обоим
  тест-таргетам — 0 совпадений вне истории.

## 5. Финальные гейты

- [ ] 5.1 Полные гейты Android: `make format && make lint && make test &&
  make android-test`. Проверка: один прогон → один отчёт,
  `test_report.py` зелёный.
- [ ] 5.2 Полные гейты iOS: `make format-ios && make ios-test`
  (канонические симуляторы, destination явно). Проверка: гейт зелёный.
- [ ] 5.3 `openspec validate list-swipe-actions --strict`. Проверка:
  валидация без ошибок.

## Workflow follow-up

- Архивация change'а (`openspec archive list-swipe-actions`) — после
  применения и ревью владельцем; пуш и сквош — по команде владельца.
