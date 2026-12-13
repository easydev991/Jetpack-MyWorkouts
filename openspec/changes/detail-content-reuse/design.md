# Design

## Context

Скелет «по центру, без Card» повторён в 4 местах: `EntryDetailContent` (`EntryDetailScreen.kt:200`), `ExerciseDetailContent` (`ExerciseDetailScreen.kt:241`), `EntryDetailContentView` (`EntryDetailScreen.swift:131`), `ExerciseDetailContentView` (`ExerciseDetailScreen.swift:194`). Фактические стили по коду (2026-12-12):

| Слот | Entry (Android) | Exercise (Android) | Entry (iOS) | Exercise (iOS) |
|---|---|---|---|---|
| иконка | `ExerciseIcon(iconNumber: Int?)`, неизвестный — не рисуется | тот же | `ExerciseIconView(Int?)` | тот же |
| название | `titleLarge`, center | тот же | `.title2`, center | тот же |
| headline | `headlineMedium` + `primary` | `headlineMedium` + `primary` | `.title` + `.semibold` + `accentColor` | `.title` + `accentColor` (без веса) |
| мета | `bodyMedium` + `onSurfaceVariant` (унифицировано, D6) | тот же | дефолтный body + `.secondary` (унифицировано, D6) | тот же |
| комментарий (текст) | `bodyMedium` + `onSurfaceVariant` | тот же | `.subheadline` + `.secondary` | тот же |
| комментарий (блок) | `surfaceVariant`, скругление 12, паддинг 12 | `surfaceContainerHigh`, 12, `16h/12v` | `secondary.opacity(0.15)`, 12, паддинг 12 | тот же цвет, `16h/12v` |

Общий скелет: `Column`/`VStack(spacing: 8)`, `fillMaxWidth`, паддинг `24h`, выравнивание по центру; комментарий — `null`/blank → блок не рисуется (Android `isNullOrBlank`, iOS trim-whitespace — семантически эквивалентны). Цвета headline на обеих платформах уже совпадают (план предполагал расхождение — не подтвердилось); реальное расхождение — iOS-вес шрифта.

Ограничения: UX-заморозка (рендер идентичен, существующие превью/тесты зелёные без правок ассертов); guard `preview_coverage` — у компонента обязательны `@Preview` в его файле; guard `no_bang_bang`, `DomainPurityTest` — не затрагиваются; `:shared` не трогается.

## Goals / Non-Goals

**Goals:**
- Одна реализация скелета на платформу вместо двух; различия экранов — параметры.
- Сохранение байт-в-байт рендера: все стили/отступы из таблицы выше переносятся как есть.

**Non-Goals:**
- Унификация остальных стилей между экранами: вес headline на iOS (`.semibold` только у записи) остаётся различием экранов; мета-шрифт изначально сохранялся различным, затем унифицирован решением владельца (D6).
- Правки экранной обёртки: TopAppBar/toolbar, алерт удаления, снекбар, UiState/VM, навигация, аналитика.
- Изменение `:shared`, строковых ресурсов, тестов.

## Decisions

### D1. Контракт Android-компонента — `DetailContent` в `ui/components/`

```kotlin
@Composable
internal fun DetailContent(
    iconNumber: Int?,
    title: String,
    headline: String,
    meta: String,
    comment: String?,
    commentContainerColor: Color,
    commentContentPadding: PaddingValues,
    modifier: Modifier = Modifier
)
```

- Стиль и цвет мета-строки не параметризуются: `bodyMedium` +
  `onSurfaceVariant` — стандартный шрифт на обоих экранах (унификация —
  D6; изначально параметр `metaStyle` сохранял legacy-разницу
  `bodySmall`/`bodyMedium`).
- `commentContainerColor` — `surfaceVariant` (запись) / `surfaceContainerHigh` (упражнение); скругление 12dp — внутри.
- `commentContentPadding` — `PaddingValues(12.dp)` (запись) / `16h/12v` (упражнение).
- Цвет headline не параметризуется: оба экрана уже рисуют `headlineMedium` + `primary`.
- `internal` (не `public`): friend-модулей нет, потребители — только экраны внутри `:app`.

Альтернативы: (а) слоты `@Composable () -> Unit` для headline/meta — отклонено: перегибает API ради одинаковых `Text`; (б) enum-вариант `DetailContentVariant` — отклонено: прячет реальные параметры, меньше гибкости при будущей третьей детали-экране.

### D2. Контракт iOS-компонента — `DetailContentView` в `Components/`

```swift
struct DetailContentView: View {
    let iconNumber: Int?
    let title: String
    let headline: String
    var headlineFontWeight: Font.Weight? = nil // .semibold — запись
    let meta: String
    let comment: String?                       // nil/пустой — блок не рисуется
    var commentPadding: EdgeInsets = EdgeInsets(top: 16, leading: 12, bottom: 16, trailing: 12)
}
```

- Цвет headline не параметризуется: оба экрана — `Color.accentColor`.
- Шрифт мета-строки не параметризуется: дефолтный body на обоих экранах (унификация — D6; изначально параметр `metaFont` сохранял legacy-разницу `.caption`/body).
- Цвет/шрифт текста комментария (`.subheadline` + `.secondary`), фон `Color.secondary.opacity(0.15)`, скругление 12 — внутри (совпадают на обоих экранах).
- Размещение `Components/` (не `Screens/Shared/`): конвенция репо — переиспользуемые UI-компоненты в `Components/` (там же прецедент общего View — `SwipeActionButtons.swift`); folder-референс подхватит файл без правки pbxproj.
- Проверка пустоты комментария — trim-whitespace (как в текущих `*ContentView`).

### D3. Миграция экранов — замена тела, не сигнатуры

- Android: `EntryDetailContent`/`ExerciseDetailContent` остаются private-компонентами своих экранов (готовят строки через `entryDetailsValueText`/`categoryLabel`/`measuredByText`/`formatDetailDateTime`) и делегируют в `DetailContent`; `DetailComment`/`ExerciseDetailComment` удаляются.
- iOS: `EntryDetailContentView`/`ExerciseDetailContentView` сохраняют вычисляемые свойства (`valueText`, `measuredByText`) и делегируют в `DetailContentView`; тела скелета удаляются.
- Публичные имена (`EntryDetailScreenContent`, `ExerciseDetailScreenContent`, state-классы) не меняются — UI-тесты и превью не трогаются.

### D4. `verticalScroll` из комментария деталей записи не переносится

В `EntryDetailContent` текст комментария имеет `.verticalScroll(rememberScrollState())`. У `Text` нет ограничения высоты (cap 200dp снят ранее), поэтому модификатор никогда не активирует скролл и не влияет на рендер — мёртвый код. В общем компонент не переносится (иначе пришлось бы добавлять параметр-флаг). Рендер идентичен, существующие тесты скролл не проверяют.

### D5. Превью компонента

- Android: в `DetailContent.kt` — пара Light/Dark с заполненным комментарием (светлый + `UI_MODE_NIGHT_YES`, `showBackground = true, locale = "ru"`, обёртка `JetpackMyWorkoutsTheme`) и пара Light/Dark без комментария (ключевое состояние «слот не резервируется»).
- iOS: один `#Preview` в `#if DEBUG` с комментарием; существующие `#Preview` экранов остаются.

### D6. Унификация шрифта мета-строки (добавлено по решению владельца 13.12)

- Мета-строка (дата записи / тип измерения) на обоих экранах — стандартный шрифт: Android `bodyMedium`, iOS дефолтный body; параметры `metaStyle`/`metaFont` удалены из контрактов D1/D2.
- Причина: legacy-разница до рефакторинга (запись `bodySmall`/`.caption` против стандартного у упражнения) после появления общего компонента выглядит как несогласованность.
- Спека `workout-entry-detail-screen` обновлена в рамках change (`bodySmall` → `bodyMedium` в сценарии «Стили элементов экрана»); `exercise-detail-screen` не меняется (уже стандартный шрифт).

## Risks / Trade-offs

- [Расхождение рендера при переносе] → миграция поэкранно с точечными прогонами превью/UI-тестов сразу после каждого экрана (порядок в tasks.md); сравнение по таблице Context.
- [9 параметров Android-компонента, 7 из них содержательные, читаются тяжело] → все параметры обязательны и позиционно осмысленны; альтернатива-enum отклонена в D1 осознанно: явные параметры честнее для будущих экранов.
- [Диффы `Screens/Entry`/`Screens/Exercises` на iOS затрагивают файлы целиком] → правки ограничены телом `*ContentView`; screen-обёртки и превью не трогаются.

## Migration Plan

Порядок в `tasks.md`: Android-компонент → миграция exercise → миграция entry (каждый шаг с точечным прогоном) → iOS-компонент → миграция exercise → миграция entry → `make ios-build` → финальные гейты. Откат — revert по файлам, экраны самодостаточны до удаления старых копий на каждом шаге.

## Open Questions

- (нет)
