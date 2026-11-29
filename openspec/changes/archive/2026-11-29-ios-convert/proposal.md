# Proposal — ios-convert (фаза 4 KMP-порта)

## Why

Фазы 1–3 собрали общее KMP-ядро в `:shared` — домен и весь data-слой
(Room KMP, DataStore, `RoomWorkoutDataRepository`) java-free и
компилируемые на обоих iOS-таргетах (архив фазы 3:
`archive/2026-11-16-move-data-to-common-main`). Android-приложение
опубликовано, iOS-приложения не существует — фаза 4 (роадмап
`.zcode/plans/kmp-ios-port.md`, «iOS-конверт») конвертирует ядро в
работающее SwiftUI-приложение: каркас проекта уже создан
(`SwiftUI-MyWorkouts/`; после сквоша задач — в составе коммита порта
381ba22 «Портирует приложение на SwiftUI»), connection-способ выбран
(XCFramework, решение владельца 16.11).

## What Changes

- **XCFramework**: gradle-задача `assembleXCFramework` в `:shared`
  (динамический фреймворк SharedKit со срезами ios-arm64-девайс и
  ios-arm64-simulator — iosX64 не подключается; был статическим при
  каркасе, переведён в динамический с embed 21.11 — preview-крэш
  KT-77872, design D1); подключение к
  таргету `SwiftUI-MyWorkouts` —
  первый вызов общего кода из Swift.
- **Композиционный корень iOS**: сборка зависимостей в Swift
  (БД через iosMain-фабрику по пути документа, scope DataStore,
  репозиторий) — аналог `MyWorkoutsApplication` на стороне приложения.
- **Порты и телеметрия**: Swift-реализации общих портов ядра
  `CrashReporter` (Firebase Crashlytics) и `ReviewFlowLauncher`
  (флаг `ReviewRequestService` + `\.requestReview`); аналитика — собственный Swift-протокол
  и enum событий в SwiftUI-слое (модель-аналог Kotlin
  `AnalyticsProvider`/`AnalyticsEvent` из `:app` — они в ядро
  `:shared` не входят и из SharedKit невидимы). Firebase iOS SDK
  подключается сразу (решение 14.11, Firebase-проект существует).
- **ViewModel — Swift**: тонкие `@Observable`-VM поверх общих
  use-case'ов (перенос VM в `commonMain`/SKIE отложен до реального
  дрейфа логики — решение 14.11); 16 экранных composable Android
  (`ui/screens/`, без корневого `RootScreen`; 13 маршрутов `Screen`)
  → SwiftUI-экраны (TabView-корень + `NavigationStack`, паритет
  маршрутов `Screen`; хаб-маршрут `overview` — экран-контейнер
  над вью статистики/рекордов/активности, design D4).
- **Локализация**: String Catalog (ru основной, en дополнительный,
  plurals включительно) — паритет `R.string` Android-версии; en-словарь
  ключей стандартных упражнений из iosMain проходит первую рантайм-
  проверку (фаза 3 отложила её на конверт).
- **Отложенная верификация фазы 3**: рантайм-проверка на iOS —
  `deleteExercise` с связанными записями возвращает `Result.failure`
  с `LinkedEntriesDeletionException` (перехват pre-check
  `countByExerciseId`, design D6 фазы 3) + прямой XCTest
  message-дискриминатора `isConstraintViolation` со сфабрикованными
  сообщениями (снятие `internal` с expect/actual-тройки, design D6).
- **Инфраструктура**: make-цели и fastlane-лейны по паттерну
  SwiftUI-Days (сборка, тесты, скриншоты); форматтер Swift-кода
  swiftformat (`.swiftformat` по образцу SwiftUI-Days, цель
  `make format-ios` отдельная от Android-`format`, гейт — pre-push-хук
  `swiftformat --lint .`); раздел iOS в AGENTS.md;
  Android-гейты (`make check`, полный android-test) — регресс-гейт:
  Android-ветка ядра не меняется (правки ядра: iosMain-маркер
  `PlatformContext`, design D2, и видимость expect/actual
  `isConstraintViolation` `internal` → public — поведение не
  меняется, design D6).
- **Иконка приложения**: AppIcon подключён в Asset Catalog —
  `Contents.json` appiconset ссылается на `MW.png`; сам png —
  локальный файл владельца (не коммитится: `.gitignore` исключает
  `*.png`).
- **Доработки после первичного ревью** (секции 9–13 tasks.md; решения
  владельца, в первичный список выше не вошли):
  - секция 9 — быстрое действие лаунчера «Добавить тренировку»
    (паритет Android add-workout-шортката: статический item в
    Info.plist, сервис `QuickActionService`, cold/warm доставка через
    сцену, guard-резолвер — задачи 9.1–9.3);
  - секция 10 — маркетплейс-скриншоты: сидер demo-данных
    (`ScreenshotDataSeeder` по launch-аргументу `-screenshotSeed`),
    SnapshotHelper + UI-тест `ScreenshotsTests`, лейн на
    `capture_screenshots`, валидационный набор 24 PNG закоммичен
    с README-таблицами (design D6/D7);
  - секция 11 — локале-зависимый резолв имён стандартных упражнений
    (словари ru/en в iosMain, выбор по локали устройства; non-ru
    локали получают en — осознанное отличие от Android, design D4);
  - секция 12 — фасад интероп-дискриминации исходов suspend-Result
    `CoreOutcome`: одно правило для трёх каналов; поведение меняется
    только в `ExercisesViewModel` (design D9);
  - секция 13 — системные пикеры формы записи/упражнения,
    optimistic-состояния тогглов и сегмента «Обзора», смена периода
    без анимации сдвига, растущее поле комментария записи (13.4),
    фикс критичного разового фриза (design D10).
- **Вне объёма change'а**: публикация ASC/TestFlight (страница ASC —
  к этапу TestFlight, решение при релизе), release-подпись на
  устройствах (provisioning уже настроен: bundle id
  `com.oleg991.SwiftUI-MyWorkouts` зарегистрирован в portal,
  Team 3PHS45582J).

## Capabilities

Нет — capability-дельты не создаются (`skip_specs: true`, прецедент
фаз 1–3): openspec-спеки описывают поведение Android-приложения,
Android-ветка в change'е не меняется; iOS-UI — новая платформа:
опубликованные спецификации переиспользуются как источник поведения,
новые capability-дельты не создаются (гейты и ревью
change'а работают по proposal/design/tasks).
