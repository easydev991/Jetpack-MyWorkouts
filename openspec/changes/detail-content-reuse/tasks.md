# Tasks

## 1. Android: общий компонент

- [x] 1.1 Создать `app/src/main/java/com/myworkouts/ui/components/DetailContent.kt` по контракту D1 design.md (скелет из EntryDetailContent — см. таблицу Context design.md: `Column`, `fillMaxWidth`, `padding(horizontal = 24.dp)`, `spacedBy(8.dp)`, центр; иконка `ExerciseIcon(iconNumber)`, название `titleLarge` center, headline `headlineMedium`+`primary`, мета `metaStyle`+`onSurfaceVariant`, комментарий — Surface `surfaceVariant`→`commentContainerColor`, скругление 12dp, паддинг `commentContentPadding`, текст `bodyMedium`+`onSurfaceVariant`; null/blank — блок не рисуется). Проверка отложена: компиляция проверится при `make guard` (1.2) или первой миграции (2.1).
- [x] 1.2 Добавить в `DetailContent.kt` превью: пары Light/Dark с комментарием и без (`showBackground = true, locale = "ru"`, `UI_MODE_NIGHT_YES`, паттерн `PreviewScaffold` (тема+фон; локальная private-копия в файле компонента). Проверка: guard `preview_coverage` зелёный — `make guard`.

## 2. Android: миграция экранов

- [x] 2.1 Мигрировать `ExerciseDetailContent` (`ExerciseDetailScreen.kt`) на вызов `DetailContent` (категория через `categoryLabel`, мета `bodyMedium`, комментарий `surfaceContainerHigh` + `16h/12v`); удалить `ExerciseDetailComment`. Проверка: `make test-one CLASS=com.myworkouts.ui.screens.exercisedetail.ExerciseDetailScreenTest` зелёный, превью экрана не правились.
- [x] 2.2 Мигрировать `EntryDetailContent` (`EntryDetailScreen.kt`) на вызов `DetailContent` (значение через `entryDetailsValueText`, мета `bodySmall`, комментарий `surfaceVariant` + паддинг 12; `verticalScroll` не переносится — D4); удалить `DetailComment` и его импорты (`Surface`, `RoundedCornerShape`, `verticalScroll`, `rememberScrollState` — если не используются в файле). Проверка: `make test-one CLASS=com.myworkouts.ui.screens.entrydetail.EntryDetailScreenTest` зелёный.
- [x] 2.3 Android-гейт: `make format && make lint && make test` — зелёные (detekt без новых находок).

## 3. iOS: общий компонент и миграция экранов

- [x] 3.1 Создать `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Components/DetailContentView.swift` по контракту D2 (VStack spacing 8, паддинг 24h; headline `.title`+`accentColor`+опциональный вес; мета `metaFont ?? .body`+`.secondary`; комментарий `.subheadline`+`.secondary`, фон `Color.secondary.opacity(0.15)`, скругление 12, `commentPadding`; trim-whitespace проверка) + `#Preview` в `#if DEBUG`. Проверка: файл виден в таргете (folder-референс, правка pbxproj не нужна).
- [x] 3.2 Мигрировать `ExerciseDetailContentView` (`Screens/Exercises/ExerciseDetailScreen.swift`) на вызов `DetailContentView` (мета дефолтный body, комментарий `16h/12v`); тело скелета удалить, `measuredByText` и фикстуры/`#Preview` экрана оставить. Проверка: `make ios-build` зелёный.
- [x] 3.3 Мигрировать `EntryDetailContentView` (`Screens/Entry/EntryDetailScreen.swift`) на вызов `DetailContentView` (headline `.semibold`, мета `.caption`, комментарий паддинг 12); тело скелета удалить, `valueText` и `#Preview` экрана оставить. Проверка: `make ios-build` зелёный; `make format-ios`.
- [x] 3.4 Точечный прогон затронутых unit-тестов: `RunSomeTests` (SwiftUI-MyWorkoutsTests) с явным destination. Проверка: тесты зелёные.

## 4. Финальные гейты

- [x] 4.1 Полный Android-гейт: `make lint && make test && make android-test` (эмулятор подключён). Проверка: один прогон — один отчёт, все зелёные.
- [x] 4.2 Полный iOS-гейт: `make ios-test` (unit+UI). Проверка: один прогон, все зелёные.
- [x] 4.3 Валидация change: `openspec validate detail-content-reuse --strict`. Проверка: ошибок нет.

## 5. Унификация шрифта мета-строки (решение владельца, design D6)

- [x] 5.1 Android: `DetailContent` — стиль мета-строки зафиксирован `bodyMedium` внутри, параметр `metaStyle` удалён (заменяет `metaStyle` из задач 1.1–2.2); экраны не передают аргумент.
- [x] 5.2 iOS: `DetailContentView` — параметр `metaFont` удалён, мета — дефолтный body (заменяет `metaFont` из задач 3.1–3.3); экраны не передают аргументы.
- [x] 5.3 Доки: спека `workout-entry-detail-screen` (сценарий «Стили элементов экрана»: `bodySmall` → `bodyMedium`), design.md (таблица Context, контракты D1/D2, новое D6), proposal.md (What Changes, спеки).
- [x] 5.4 Гейты: `make format && make lint && make test` и `make ios-build` — зелёные.
