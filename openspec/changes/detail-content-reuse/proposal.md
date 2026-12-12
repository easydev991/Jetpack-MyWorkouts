# Proposal

## Why

Вёрстка деталей записи и деталей упражнения — один скелет «по центру, без Card» (иконка → название → headline-строка → мета-строка → комментарий в тональном блоке) — продублирована в 4 файлах (2 экрана × 2 платформы). Любая правка скелета требует синхронной правки 4 копий — риск расползания паритета между экранами и платформами.

## What Changes

- Новый общий компонент контента на каждой платформе: Android — `ui/components/DetailContent.kt` (+ обязательные превью), iOS — `Utilities/DetailContentView.swift` (+ `#Preview`).
- Android: `EntryDetailContent` и `ExerciseDetailContent` переписаны на вызов общего компонента, локальные копии скелета и комментарии-блоки (`DetailComment`, `ExerciseDetailComment`) удалены.
- iOS: `EntryDetailContentView` и `ExerciseDetailContentView` переписаны на вызов общего компонента, их тела скелета удалены.
- Различия экранов — параметры компонента: стиль мета-строки, контейнер/паддинги комментария (Android), вес headline-шрифта, шрифт мета-строки, паддинги комментария (iOS).
- Поведение, навигация, удаление, аналитика, UiState/VM, существующие превью и тесты — без изменений (UX-заморозка: рендер до и после идентичен).
- Спеки не меняются (`skip_specs: true` в `.openspec.yaml`): behavioral-дельты нет, стили остаются зафиксированными в `workout-entry-detail-screen` и `exercise-detail-screen` на своих текущих значениях.

## Capabilities

### New Capabilities

- (нет — чистовой рефакторинг представления, новых поведений не вводится)

### Modified Capabilities

- (нет — требования `workout-entry-detail-screen` и `exercise-detail-screen` не меняются)

## Impact

- Android: новый `app/src/main/java/com/myworkouts/ui/components/DetailContent.kt`; правки `app/src/main/java/com/myworkouts/ui/screens/entrydetail/EntryDetailScreen.kt` и `app/src/main/java/com/myworkouts/ui/screens/exercisedetail/ExerciseDetailScreen.kt` (только content-компоненты).
- iOS: новый `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Utilities/DetailContentView.swift`; правки `Screens/Entry/EntryDetailScreen.swift` и `Screens/Exercises/ExerciseDetailScreen.swift` (только `*ContentView`).
- Не затрагивается: `:shared`, ViewModel, UiState, навигация, строковые ресурсы, `app/src/androidTest/`, Swift-тесты.
