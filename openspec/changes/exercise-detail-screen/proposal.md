# Proposal

## Why

У упражнения нет экрана просмотра: единственный вход к его данным —
контекстное меню по долгому нажатию (Android) / свайпы (iOS). Тап по
строке каталога ничего не делает. Нужен просмотр с действиями «Изменить»
и «Удалить» по аналогии с деталями записи на главном экране.

## What Changes

- Тап по строке каталога упражнений открывает новый экран просмотра
  упражнения (Android + iOS, полный паритет).
- Контент экрана — все поля формы создания/изменения без редактирования:
  иконка, название, категория (через `categoryLabel`), тип измерения,
  комментарий. Раскладка утверждена черновиком (вариант «По центру»,
  паритет деталей записи); временный черновик
  `ExerciseDetailContentDrafts.kt` заменяется чистовой реализацией с той
  же версткой.
- Навбар: «назад» всегда; у кастомного упражнения — «Изменить»
  (существующий `ExerciseCreate` edit-режим) и «Удалить» (алерт
  подтверждения + существующая логика удаления с пре-чеком и
  типизированными снекбарами ошибок); у стандартного — без действий
  (зеркалит меню: стандартное нельзя изменить/удалить).
- Успешное удаление возвращает к списку; список обновляется реактивно.
- Существующие взаимодействия списка не меняются: long-press меню
  (Android) и свайпы (iOS) работают как раньше; вкладка «Категории» и
  экран «Архив» вне скоупа (строки архива остаются некликабельными).
- Аналитика: `AppScreen.ExerciseDetailScreen` (breadcrumbs) +
  `UserActionType.OPEN_EXERCISE_DETAIL` на тапе по строке (обе платформы).

## Capabilities

### New Capabilities

- `exercise-detail-screen`: экран просмотра упражнения — маршрут и
  навигация, контент «по центру», навбар по типу упражнения, удаление с
  подтверждением и ошибками, состояние «не найдено», локализация ru/en.

### Modified Capabilities

- `exercises-screen`: строка каталога упражнений становится кликабельной
  (тап → экран просмотра) — новое требование о жесте тапа; long-press
  меню и свайпы не меняются.
- `non-tab-screen-navigation`: `Screen.ExerciseDetail` добавляется в
  sealed `Screen` (паттерн `Screen.EntryDetail`); нижняя навигация
  скрыта на маршруте просмотра.

## Impact

- `:app`: `ExercisesScreen`/`ExerciseListItemRow` (колбэк тапа),
  `navigation/Screen.kt` (+ `Screen.ExerciseDetail`),
  `NavDestinationsExercises.kt`, `screenForRoute` в `RootScreen.kt`,
  новый пакет `ui/screens/exercisedetail/` (экран),
  `ui/state/ExerciseDetailUiState`, `ui/viewmodel/ExerciseDetailViewModel`,
  `analytics/AnalyticsEvent.kt` (+ `ExerciseDetailScreen`,
  `OPEN_EXERCISE_DETAIL`), строки ru/en; удаление черновика
  `ExerciseDetailContentDrafts.kt`.
- `:shared`: без изменений (данные упражнения уже в репозитории).
- iOS: `Screens/Exercises/` (тап строки, новый экран),
  `ViewModels/ExerciseDetailViewModel`, `RouteContainers.swift` /
  `RootView.swift`, `Services/Telemetry/AnalyticsEvent.swift`,
  `Localizable.xcstrings`.
- Тесты: unit VM (JVM + Swift Testing), инструментальные/UI-тесты тапа и
  удаления.
