# Tasks

## 1. Android: общий компонент

- [ ] 1.1 Создать `app/src/main/java/com/myworkouts/ui/components/DetailContent.kt` по контракту D1 design.md (скелет из EntryDetailContent — см. таблицу Context design.md: `Column`, `fillMaxWidth`, `padding(horizontal = 24.dp)`, `spacedBy(8.dp)`, центр; иконка `ExerciseIcon(iconNumber)`, название `titleLarge` center, headline `headlineMedium`+`primary`, мета `metaStyle`+`onSurfaceVariant`, комментарий — Surface `surfaceVariant`→`commentContainerColor`, скругление 12dp, паддинг `commentContentPadding`, текст `bodyMedium`+`onSurfaceVariant`; null/blank — блок не рисуется). Проверка отложена: компиляция проверится при `make guard` (1.2) или первой миграции (2.1).
- [ ] 1.2 Добавить в `DetailContent.kt` превью: пары Light/Dark с комментарием и без (`showBackground = true, locale = "ru"`, `UI_MODE_NIGHT_YES`, паттерн `PreviewScaffold` (тема+фон; локальная private-копия в файле компонента). Проверка: guard `preview_coverage` зелёный — `make guard`.

## 2. Android: миграция экранов

- [ ] 2.1 Мигрировать `ExerciseDetailContent` (`ExerciseDetailScreen.kt`) на вызов `DetailContent` (категория через `categoryLabel`, мета `bodyMedium`, комментарий `surfaceContainerHigh` + `16h/12v`); удалить `ExerciseDetailComment`. Проверка: `make test-one CLASS=com.myworkouts.ui.screens.exercisedetail.ExerciseDetailScreenTest` зелёный, превью экрана не правились.
- [ ] 2.2 Мигрировать `EntryDetailContent` (`EntryDetailScreen.kt`) на вызов `DetailContent` (значение через `entryDetailsValueText`, мета `bodySmall`, комментарий `surfaceVariant` + паддинг 12; `verticalScroll` не переносится — D4); удалить `DetailComment` и его импорты (`Surface`, `RoundedCornerShape`, `verticalScroll`, `rememberScrollState` — если не используются в файле). Проверка: `make test-one CLASS=com.myworkouts.ui.screens.entrydetail.EntryDetailScreenTest` зелёный.
- [ ] 2.3 Android-гейт: `make format && make lint && make test` — зелёные (detekt без новых находок).

## 3. iOS: общий компонент и миграция экранов

- [ ] 3.1 Создать `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Utilities/DetailContentView.swift` по контракту D2 (VStack spacing 8, паддинг 24h; headline `.title`+`accentColor`+опциональный вес; мета `metaFont ?? .body`+`.secondary`; комментарий `.subheadline`+`.secondary`, фон `Color.secondary.opacity(0.15)`, скругление 12, `commentPadding`; trim-whitespace проверка) + `#Preview` в `#if DEBUG`. Проверка: файл виден в таргете (folder-референс, правка pbxproj не нужна).
- [ ] 3.2 Мигрировать `ExerciseDetailContentView` (`Screens/Exercises/ExerciseDetailScreen.swift`) на вызов `DetailContentView` (мета дефолтный body, комментарий `16h/12v`); тело скелета удалить, `measuredByText` и фикстуры/`#Preview` экрана оставить. Проверка: `make ios-build` зелёный.
- [ ] 3.3 Мигрировать `EntryDetailContentView` (`Screens/Entry/EntryDetailScreen.swift`) на вызов `DetailContentView` (headline `.semibold`, мета `.caption`, комментарий паддинг 12); тело скелета удалить, `valueText` и `#Preview` экрана оставить. Проверка: `make ios-build` зелёный; `make format-ios`.
- [ ] 3.4 Точечный прогон затронутых unit-тестов: `RunSomeTests` (SwiftUI-MyWorkoutsTests) с явным destination. Проверка: тесты зелёные.

## 4. Финальные гейты

- [ ] 4.1 Полный Android-гейт: `make lint && make test && make android-test` (эмулятор подключён). Проверка: один прогон — один отчёт, все зелёные.
- [ ] 4.2 Полный iOS-гейт: `make ios-test` (unit+UI). Проверка: один прогон, все зелёные.
- [ ] 4.3 Валидация change: `openspec validate detail-content-reuse --strict`. Проверка: ошибок нет.
