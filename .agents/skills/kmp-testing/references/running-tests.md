# Запуск KMP-тестов :shared — точечные команды и отчёты

Все команды — из корня репозитория. Правила одного прогона — контракт
п.1 SKILL.md и `.opencode/rules/test-execution.md`.

## Таргеты и задачи

| Что | Команда |
|---|---|
| commonTest на android-таргете (JVM) | `./gradlew :shared:testAndroidHostTest` |
| commonTest на iOS-симуляторе | `./gradlew :shared:iosSimulatorArm64Test` |
| Компиляция iOS-таргетов (без тестов) | `./gradlew :shared:compileKotlinIosArm64 :shared:compileKotlinIosSimulatorArm64` |
| Полный гейт (JVM-слой) | `make test` → `run_tests` вызывает `test` (`:app`) + `:shared:testAndroidHostTest`; для :shared-изменений дополнительно обязателен `iosSimulatorArm64Test` из строки выше — см. checklist SKILL.md |

- `:shared:testDebugUnitTest` **не существует** (single-variant
  KMP-плагин AGP 9) — голый прогон вернёт «Task not found».
- `:shared` без флейворов: голые имена задач однозначны. Для `:app`
  наоборот — только flavor-квалифицированные
  (`testGithubDebugUnitTest`, `connectedGithubDebugAndroidTest`).
- Точечный фильтр класса — стандартный механизм Gradle Test-задач:
  `./gradlew :shared:testAndroidHostTest --tests "<FQN>"`. Задача
  single-variant; фильтр для `:shared` не прогонялся — поведение может
  отличаться от `:app`.

## Отчёты

- XML commonTest: `shared/build/test-results/`.
- С задачи 1.3 change'а `move-domain-to-common-main` Makefile-цель
  `test` делает **два** прогона отчёта:
  ```bash
  python3 scripts/test_report.py app/build/test-results
  python3 scripts/test_report.py shared/build/test-results
  ```
- Повторный `make test`/`find` ради сводки запрещён — отчёт уже напечатан.
- Свежесть XML сверять по mtime: старые XML прошлых прогонов сбивают
  сводку.

## iOS-прогон: требования окружения

- macOS + Xcode (проверено: 27.2), симуляторы установлены
  (`xcrun simctl list devices available`).
- Kotlin/Native toolchain 2.4.21 — уже скачан в `~/.konan` (после
  компиляций фазы 1); чистить `~/.konan` запрещено без явного одобрения
  (теряются десятки минут на перекачку зависимостей).
- Первый запуск `iosSimulatorArm64Test` дольше JVM (загрузка konan-целей).

## Gotcha других слоёв (не :shared)

- Свайп-импорты и «зависший» connected-прогон — см. навык
  `kotlin-ui-testing` (androidTest-слой, к `:shared` не относится).
