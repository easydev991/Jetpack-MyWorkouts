# Примеры локализации (реальный код Jetpack-MyWorkouts)

## Простые строки

### Добавление новой строки

```xml
<!-- app/src/main/res/values/strings.xml -->
<string name="entry_section_yesterday">Вчера</string>

<!-- app/src/main/res/values-en/strings.xml -->
<string name="entry_section_yesterday">Yesterday</string>
```

### Использование в коде

```kotlin
// В composable — stringResource (MainScreen.kt, SectionDateFormatter.kt)
val yesterdayLabel = stringResource(R.string.entry_section_yesterday)
```

`getString` — только вне композиции, через `LocalContext`:

```kotlin
// MoreScreen.kt
val shareText = context.getString(R.string.share_text, appName)
```

## Множественное число (Plurals)

### Пример «день/дня/дней»

```xml
<!-- app/src/main/res/values/strings.xml -->
<plurals name="overview_streak_days">
    <item quantity="one">%1$d день</item>
    <item quantity="few">%1$d дня</item>
    <item quantity="many">%1$d дней</item>
    <item quantity="other">%1$d дня</item>
</plurals>
```

### Использование в коде

```kotlin
// DurationFormatter.kt — часовая часть длительности
val hoursText = pluralStringResource(R.plurals.entry_duration_hours, hours, hours)

// ActivityScreen.kt — подпись рекорда серии
@Composable
private fun recordLabel(recordStreakDays: Int): String =
    stringResource(R.string.overview_streak_record) + " " +
        pluralStringResource(
            R.plurals.overview_streak_days,
            recordStreakDays,
            recordStreakDays
        )
```

Первый числовой аргумент — для выбора quantity, последующие — подстановки `%1$d`.

Локализация частей строки без склонения («мин»/«мин»): вместо plurals —
обычные строки `entry_duration_minutes_short` / `entry_duration_seconds_short`.

## Форматирование строк

### Позиционные аргументы `%1$s` / `%1$d`

```xml
<!-- app/src/main/res/values/strings.xml -->
<string name="entry_list_delete_dialog_message">Удалить «%1$s»?</string>

<!-- app/src/main/res/values-en/strings.xml -->
<string name="entry_list_delete_dialog_message">Delete "%1$s"?</string>
```

```kotlin
// EntryDeleteDialog.kt
Text(stringResource(R.string.entry_list_delete_dialog_message, itemName))
```

```xml
<!-- app/src/main/res/values/strings.xml -->
<string name="app_version">Версия приложения: %1$s</string>
<string name="feedback_body">Версия Android: %1$s\nВерсия приложения: %2$s\n- …</string>
```

Несколько аргументов — нумерованные `%1$s`, `%2$s`, чтобы порядок можно
было менять при переводе. `\n` — внутри XML-литерала строки.

## Форматирование дат

### `ui/util/SectionDateFormatter.kt`

Чистая функция принимает готовые локализованные части; UI-обёртка
подтягивает ресурсы, форматтеры — с локалью по умолчанию:

```kotlin
@Composable
internal fun sectionDateLabelResource(
    date: LocalDate,
    today: LocalDate
): String? {
    val yesterdayLabel = stringResource(R.string.entry_section_yesterday)
    val currentYearFormatter = remember { DateTimeFormatter.ofPattern("EEE, d MMM") }
    val archiveFormatter = remember { DateTimeFormatter.ofPattern("EEE, dd.MM.yyyy") }
    return sectionDateLabel(
        date = date,
        today = today,
        yesterdayLabel = yesterdayLabel,
        currentYearFormatter = currentYearFormatter,
        archiveFormatter = archiveFormatter
    )
}
```

Результат: «Сегодня» — `null` (без заголовка), «Вчера», `Вт, 5 фев` для
текущего года, `Вт, 05.02.2024` для прошлых лет. Ветвление ru/en вручную
не пишется — локаль подставляет `DateTimeFormatter` по умолчанию.

## Группировка префиксами

Префикс = экран/фича (см. `app/src/main/res/values/strings.xml`):

```xml
<!-- Экран упражнений -->
<string name="exercise_delete_error_used_in_workouts">Это упражнение уже используется в тренировках</string>
<string name="exercise_delete_error_standard">Нельзя удалить стандартное упражнение</string>

<!-- Категории -->
<string name="category_delete_error_used_by_exercises">Эта категория уже используется в упражнении</string>

<!-- Записи тренировок -->
<string name="entry_section_yesterday">Вчера</string>
<string name="entry_list_delete_dialog_message">Удалить «%1$s»?</string>
<string name="entry_duration_minutes_short">мин</string>

<!-- Обзор/статистика -->
<plurals name="overview_streak_days">…</plurals>
```

## Ошибки

### Маппинг типизированной ошибки на текст

`DeleteExerciseError` приходит из `:shared` (sealed-иерархия, потребляется
и Swift-стороной); текст ресурса выбирается в UI-слое:

```kotlin
// ExercisesScreen.kt
private fun deleteErrorText(error: DeleteExerciseError): String =
    when (error) {
        DeleteExerciseError.HasLinkedEntries ->
            stringResource(R.string.exercise_delete_error_used_in_workouts)
        DeleteExerciseError.StandardExercise ->
            stringResource(R.string.exercise_delete_error_standard)
        DeleteExerciseError.LastActive ->
            stringResource(R.string.exercise_last_active_delete_error)
        DeleteExerciseError.Other ->
            stringResource(R.string.exercise_delete_error_generic)
    }
```

Паттерн повторяется для категорий — `categoryDeleteErrorText` с ресурсами
`category_delete_error_*`.

### Ошибка импорта/экспорта

```xml
<!-- app/src/main/res/values/strings.xml -->
<string name="error_invalid_backup">Файл не является резервной копией или повреждён</string>
```

```kotlin
// AppDataScreen.kt
AppDataResult.ERROR_INVALID_FILE -> R.string.error_invalid_backup to Toast.LENGTH_LONG
```

Приложение offline-only: сетевых ошибок в ресурсах нет и быть не должно
(см. Conventions в `AGENTS.md`).

## Логирование

**Важно:** Все логи пишутся на русском языке — ловит guard-тест
`log_messages_in_russian` (ConventionGuardTest). Реальные примеры:

```kotlin
// Правильно (ExercisesViewModel.kt, AppDataViewModel.kt, MoreScreen.kt)
Log.e(LOG_TAG, "Не удалось удалить упражнение id=$id: ${error.message}", error)
Log.e(LOG_TAG, "Не удалось открыть поток: ${e.message}")
Log.e("MoreScreen", "Почтовый клиент не найден", e)

// Неправильно — push не пройдёт guard
Log.e(TAG, "Failed to delete exercise: ${error.message}")
```

## Чек-лист проверки

Перед коммитом изменений в локализации:

- [ ] Добавлены строки в оба файла (ru и en)
- [ ] Имена строк уникальны
- [ ] Имена строк соответствуют конвенции (lowercase_with_underscores)
- [ ] Использованы префиксы для группировки
- [ ] Plurals определены корректно для обоих языков
- [ ] Параметры форматирования совпадают по количеству и типу
- [ ] Логи на русском языке
- [ ] Проверено на обоих языках устройства (если возможно)
