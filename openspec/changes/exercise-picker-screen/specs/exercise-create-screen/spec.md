# Spec Delta

## MODIFIED Requirements

### Requirement: Сохранение — create/addExercise и edit/updateExercise с popBackStack

`ExerciseCreateViewModel.save(onSaved: (Long) -> Unit)` SHALL начинаться
с guard `if (!state.canSave) return`, сборка `Exercise` —
`draftOf(state, original)`. При `Result.success` SHALL вызываться
`onSaved(id)` с id сохранённого упражнения (create — id вставки,
edit — id оригинала); при запуске с экрана выбора — возврат сразу на
экран записи, иначе `popBackStack()`. При `Result.failure` —
`isSaveError = true`, экран НЕ закрывается.

#### Scenario: Успешное сохранение — экран закрывается

- **WHEN** пользователь нажимает «Сохранить» с заполненной формой в
  create-режиме AND `repository.addExercise` возвращает `Result.success`
- **THEN** `onSaved(...)` вызывается ровно один раз с id вставленного
  упражнения
- **AND** в репозиторий передан `Exercise` с `isCustom = true`,
  `createdAt ≈ System.currentTimeMillis()` (в пределах теста ±5s),
  `name = name.trim()`, `category`, `measuredBy`, `comment`, `iconNumber`
  — как описано

#### Scenario: Успешное редактирование — updateExercise вместо addExercise

- **WHEN** пользователь нажимает «Сохранить» в edit-режиме AND
  `repository.updateExercise` возвращает `Result.success`
- **THEN** `repository.addExercise` НЕ вызывается
- **AND** `onSaved(...)` вызывается ровно один раз с id оригинала
  (экран закрывается)
- **AND** переданный `Exercise` сохраняет `id` и `createdAt` оригинала,
  а `name`/`category`/`measuredBy`/`comment`/`iconNumber` взяты из формы
  (с trim для текстовых)

#### Scenario: Сохранение с экрана выбора — возврат на форму записи

- **WHEN** экран создания упражнения открыт с экрана выбора
  (create-режим) AND сохранение успешно
- **THEN** пользователь возвращается сразу на экран записи с выбранным
  новым упражнением — экран создания и экран выбора убираются из стека
- **AND** edit-режим с экрана выбора не запускается — для него действует
  обычный возврат

#### Scenario: Неуспешное сохранение — флаг ошибки

- **WHEN** пользователь нажимает «Сохранить» AND репозиторий возвращает
  `Result.failure`
- **THEN** `UiState.isSaveError == true`
- **AND** `onSaved(...)` НЕ вызывается

#### Scenario: Тап при canSave = false — no-op

- **WHEN** пользователь нажимает «Сохранить» при `canSave == false`
  (невалидная форма или edit без изменений)
- **THEN** репозиторий НЕ вызывается
- **AND** `onSaved(...)` НЕ вызывается

#### Scenario: Иконка сохраняется при создании

- **WHEN** пользователь заполняет create-форму, выбрав иконку номер 7,
  AND нажимает «Сохранить»
- **THEN** в репозиторий передан `Exercise` с `iconNumber == 7`

#### Scenario: Иконка сохраняется при редактировании

- **WHEN** в edit-режиме упражнения с `iconNumber == 5` пользователь
  выбрал иконку номер 9 AND нажимает «Сохранить»
- **THEN** в репозиторий передан `Exercise` с `id` оригинала и
  `iconNumber == 9`

#### Scenario: draftOf — единая точка нормализации

- **WHEN** `save()` собирает `Exercise` (паттерн «единая точка
  нормализации», design Decision 2; хелпер-сборщик черновика живёт в
  `ExerciseCreateViewModel.kt`)
- **THEN** конструкция `Exercise` НЕ собирается инлайн в `save()` —
  любое расхождение между сборкой для diff-а `hasChanges` и сборкой для
  записи в репозиторий нарушает «единую точку нормализации»
- **AND** инварианты сборки: `name = state.name?.trim()` с отсечением
  blank; `comment = state.comment?.trim()?.takeIf { it.isNotEmpty() }`;
  `iconNumber = state.iconNumber`
- **AND** запрещён оператор `!!` (AGENTS.md): `null`-извлечения
  обрабатываются early-return внутри `draftOf`
- **AND** верхний guard симметричен `EntryCreateViewModel.save`

#### Scenario: Ветвление create/edit при сохранении

- **WHEN** `isEditMode == false` (create)
- **THEN** `Exercise` собирается с `id = 0L`, `isCustom = true`,
  `createdAt = System.currentTimeMillis()`, остальные поля из формы →
  `repository.addExercise(exercise)`; id вставки попадает в `onSaved(id)`
- **WHEN** `isEditMode == true` (edit)
- **THEN** `id`/`createdAt`/`isCustom` берутся из загруженного
  оригинала, остальные поля из формы →
  `repository.updateExercise(exercise)`; в `onSaved(id)` уходит
  id оригинала
