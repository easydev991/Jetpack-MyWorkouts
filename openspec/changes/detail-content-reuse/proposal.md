# Proposal

## Why

Вёрстка деталей записи и деталей упражнения — один скелет «по центру, без Card» (иконка → название → headline-строка → мета-строка → комментарий в тональном блоке) — продублирована в 4 файлах (2 экрана × 2 платформы). Любая правка скелета требует синхронной правки 4 копий — риск расползания паритета между экранами и платформами.

## What Changes

- Новый общий компонент контента на каждой платформе: Android — `ui/components/DetailContent.kt` (+ обязательные превью), iOS — `Components/DetailContentView.swift` (+ `#Preview`).
- Android: `EntryDetailContent` и `ExerciseDetailContent` переписаны на вызов общего компонента, локальные копии скелета и комментарии-блоки (`DetailComment`, `ExerciseDetailComment`) удалены.
- iOS: `EntryDetailContentView` и `ExerciseDetailContentView` переписаны на вызов общего компонента, их тела скелета удалены.
- Различия экранов — параметры компонента: контейнер/паддинги комментария (Android), вес headline-шрифта, паддинги комментария (iOS). Мета-строка — стандартный шрифт на обоих экранах (унификация по решению владельца, design D6).
- Поведение, навигация, удаление, аналитика, UiState/VM, существующие превью и тесты — без изменений; единственное визуальное изменение — мета-шрифт деталей записи (см. строку выше).
- Спеки: `skip_specs: true` (дельты не создаются). Единственная поведенческая правка — мета-шрифт деталей записи унифицирован до стандартного (решение владельца, design D6) с точечным обновлением сценария «Стили элементов экрана» в `workout-entry-detail-screen`; остальные стили остаются на текущих значениях.

## Capabilities

### New Capabilities

- (нет — чистовой рефакторинг представления, новых поведений не вводится)

### Modified Capabilities

- (нет — требования `workout-entry-detail-screen` и `exercise-detail-screen` не меняются)

## Impact

- Android: новый `app/src/main/java/com/myworkouts/ui/components/DetailContent.kt`; правки `app/src/main/java/com/myworkouts/ui/screens/entrydetail/EntryDetailScreen.kt` и `app/src/main/java/com/myworkouts/ui/screens/exercisedetail/ExerciseDetailScreen.kt` (только content-компоненты).
- iOS: новый `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Components/DetailContentView.swift`; правки `Screens/Entry/EntryDetailScreen.swift` и `Screens/Exercises/ExerciseDetailScreen.swift` (только `*ContentView`).
- Не затрагивается: `:shared`, ViewModel, UiState, навигация, строковые ресурсы, `app/src/androidTest/`, Swift-тесты.
