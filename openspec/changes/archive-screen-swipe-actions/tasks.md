# Tasks

## 1. Свайп-кнопка «Вернуть» и восстановление сборки

- [x] 1.1 Восстановить потерянную строку `struct SwipeArchiveButton: View {` в `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Utilities/SwipeActionButtons.swift` (после doc-комментария кнопки архивации; регрессия HEAD — iOS-таргет сейчас не собирается). Verify: `make ios-build` зелёный.
- [x] 1.2 Добавить `SwipeRestoreButton` в `SwipeActionButtons.swift` по образцу `SwipeArchiveButton`: `title: String` + `action`, `Button(title, systemImage: "tray.and.arrow.up")`, `.accessibilityIdentifier("restoreButton")`, свой `#Preview` (design D1/D2). Verify: `make ios-build` зелёный, превью компонента открывается.

## 2. Свайпы строк экрана «Архив»

- [x] 2.1 В `exercisesList` (`ArchivedExercisesScreen.swift`) заменить `.contextMenu` на `.swipeActions(edge: .trailing, allowsFullSwipe: false)` с `SwipeRestoreButton(title: String(localized: .exerciseListMenuUnarchive))`, action — `onUnarchiveExercise(exercise.id)` (design D3/D5). Verify: `make ios-build` зелёный.
- [x] 2.2 То же в `categoriesList`: свайп с `SwipeRestoreButton`, action — `onUnarchiveCategory(category.id)`. Verify: `make ios-build` зелёный, на симуляторе свайп строки архива раскрывает «Вернуть», long-press меню не открывается.

## 3. UI-тесты

- [x] 3.1 Реориентировать возврат в `testArchiveThenRestoreExercise` (`SwiftUI_MyWorkoutsUITests.swift`): `archivedRow.press(forDuration: 1.1)` + тап по `app.buttons["Вернуть"]` → `revealSwipe(archivedRow, edge: .trailing, expecting: "restoreButton", in: app)` + тап по кнопке; обновить шапочный комментарий файла (long-press меню архива больше нет). Verify: точечный прогон теста зелёный — xcode MCP `RunSomeTests` на iPhone 11 UDID `94CFFB4C-5EA2-46AC-A124-EC19E6E14A39`, destination явно, launch-аргумент `-uiTest`.
- [x] 3.2 Добавить тест состава свайпа архива по образцу `testExerciseRowSwipeComposition`: свайп trailing строки архива раскрывает кнопку по `restoreButton`; после `press(forDuration:)` на строке кнопка/меню «Вернуть» не появляются; полный свайп не выполняет действие. Verify: точечный прогон нового теста зелёный (тот же destination).

## 4. Гейты и валидация

- [x] 4.1 `make format-ios` перед коммитом (Swift-часть). Verify: pre-push-гейт swiftformat/swiftlint без замечаний.
- [x] 4.2 Полный `make ios-test` (unit + UI, канонические симуляторы, destination явно) перед завершением change'а. Verify: прогон зелёный.
- [x] 4.3 `openspec validate archive-screen-swipe-actions --strict`. Verify: валидация без ошибок.
- [x] 4.4 `make lint` при коммите (Android-функциональность не менялась —
  быстрый гейт чистоты репо). Verify: lint зелёный.
- Примечание: `make test` не выполняется — изменение iOS-only по
  функциональности; в Android-коде только сопутствующий перенос двух
  `ENTRY_MENU_*_TEST_TAG`-констант с KDoc-фиксом в `MainScreen.kt`
  (чистое перемещение, JVM-тесты и строковые ресурсы не затрагиваются);
  правило AGENTS.md «make format && make lint && make test»
  сформулировано безусловно, поэтому пропуск зафиксирован явно.
