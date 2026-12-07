---
name: kmp-testing
description: >
  Тестирование KMP-домена :shared в Jetpack-MyWorkouts: commonTest на
  kotlin.test (НЕ JUnit 5/MockK), прогон через :shared:testAndroidHostTest
  (single-variant KMP-плагин AGP 9 — вариантной testDebugUnitTest не
  существует) и :shared:iosSimulatorArm64Test, отчёты
  shared/build/test-results, gotchas Kotlin/Native (имена тестов,
  сверка тест-каунов таргетов), NO-SOURCE-скип detekt,
  тесты границы суток kotlinx-datetime.
  Использовать при написании commonTest-тестов, настройке KMP-гейтов,
  отладке Kotlin/Native-падений и миграции java.* → kotlinx.*.
---

# KMP Testing — kmp-testing skill

## Overview

Этот skill — для тестов `:shared` (KMP-модуль домена). Стек commonTest:
**kotlin.test** (`kotlin.test.Test`, `assertEquals`, `assertFailsWith`).
**MockK в commonMain недоступен** — вместо mock'ов домен тестируется на
Fakes. JVM-тесты домена остаются в `app/src/test` (JUnit 5 + MockK,
golden-тесты `org.json` — независимый эталон) — это отдельный слой,
см. навык `kotlin-testing`.

Ключевой факт запуска: **`:shared:testDebugUnitTest` и голый
`:shared:test` не существуют**. Single-variant KMP-плагин AGP 9
вариантных test-задач не создаёт (проверено dry-run «Task not found»);
целевая JVM unit-тест-задача — `:shared:testAndroidHostTest`, подключена
opt-in `withHostTest { }` в androidLibrary-блоке
`shared/build.gradle.kts`. Есть ещё bare-агрегат `:shared:testAndroid`
(«Run unit tests for all variants») — его граф сводится к той же
hostTest-задаче, отдельно запускать незачем.

## Agent behavior contract (следуй этим правилам)

1. Перед запуском любого прогона убедись, что предыдущий завершён
   (один прогон → один отчёт; перезапуск «поймать причину» запрещён —
   упавшие тесты читаются из отчёта).
2. Точечный прогон по умолчанию (`make test-one CLASS=<FQN>`); полный
   сьют — только закрывающий гейт перед коммитом задачи.
3. Гейт `:shared` — `make test-kmp`: JVM и iOS-таргеты подряд со
   **сверкой тест-каунтов** (0 тестов и расхождение таргетов — ошибка;
   зелёный `testAndroidHostTest` ничего не гарантирует, если
   `iosSimulatorArm64Test` не компилируется).
4. Никогда не «чинь» красный тест правкой ассерта — разбирай причину
   по коду домена.
5. Новые интеграционные тесты ViewModel/репозитория — не в commonTest
   (они остаются в `app/src`/androidTest — см. соответствующие навыки).

## Инфраструктура commonTest

- Зависимость `kotlin("test")` подключена в `commonTest.dependencies`
  `shared/build.gradle.kts` — общая для таргетов, версия следует за
  Kotlin-плагином (записи в `libs.versions.toml` нет).
- detekt `source.setFrom` включает `src/commonTest/kotlin` заранее:
  до появления каталога таск скипается по NO-SOURCE; комментарий рядом
  обновляется при снятии скипа.
- ktlint покрывает `:shared` корневым `ktlintCheck`; правило
  `ktlint_standard_filename` для модуля отключено (файлы именованы по
  операции — `ComputeStreaks.kt` и т.п.).

## Gotchas Kotlin/Native (заимствовано и адаптировано)

- **Имена тестов**: snake_case без backticks во всех source set'ах
  (Kotlin/Native отвергает запятые в backtick-именах, JVM принимает —
  backticks запрещены целиком, ловит guard-тест ConventionGuardTest,
  правило backtick_test_names).
- **Один таргет — не доказательство**: commonTest компилируется
  отдельно под каждый таргет; несоответствие видится только вторым
  прогоном (см. контракт п.3).
- **`withTimeout` внутри `runTest`** идёт по виртуальному времени и не
  истекает — помощникам с реальным поллингом нужен реальный диспетчер
  (`withContext(Dispatchers.Default)`).
- expect/actual в `:shared` пока не используются; при появлении —
  расходящиеся конструкторы actual'ов ломают один из таргетов:
  интерфейс + per-platform классы + тестовый Fake.

## Даты: kotlinx-datetime и граница суток

Модели домена хранят даты как epoch millis (`Long`). После change'а
`move-domain-to-common-main` (фаза 2) статистика живёт в `commonMain`
`:shared` на `kotlinx-datetime`: сигнатуры принимают
`kotlinx.datetime.LocalDate`/`kotlin.time.Instant`/`TimeZone`
(`kotlinx.datetime.Instant`-тайпалиас удалён в kotlinx-datetime 0.8.0),
source set `jvmDomain` расформирован и `java.time` из `:shared`
исчезло полностью — `java.time` остался только в ui-уровне `:app`
(конвертация kotlinx → java на границе вызова).

- Семантика зоны сохраняется: `TimeZone.currentSystemDefault()` ≡
  `ZoneId.systemDefault()` (системная зона устройства) — конвертация
  epoch millis → календарный день идентична.
- Обязательные JVM-тесты границы суток (`app/src/test`, design D4):
  запись в 23:59:59 и 00:00:01; `today` на другом дне относительно
  последней записи; полночь внутри `window`. Достаточно JVM-прогона
  `:app`; iOS-прогон commonTest покрывает компиляцию домена.

## Routing map (читай нужное быстро)

- Команды прогонов, отчёты, freshness XML → `references/running-tests.md`
- JVM-тесты домена в `app/src/test` (JUnit 5, MockK, golden) → навык
  `kotlin-testing`
- androidTest/Compose UI → навык `kotlin-ui-testing`
- Правила одного прогона → `.opencode/rules/test-execution.md`
- Структура source sets и guard-пути → `AGENTS.md` (разделы
  Project Structure / Tests)

## Verification checklist

- [ ] Тесты commonTest на `kotlin.test`, без MockK.
- [ ] Прогон: `:shared:testAndroidHostTest` + `:shared:iosSimulatorArm64Test`
      — оба зелёные, тест-кауны сверены.
- [ ] Полный гейт `make test` зелёный — `:app` потребляет домен `:shared`
      (детали — «Полный гейт» в `references/running-tests.md`).
- [ ] В отчёте `test_report.py` тесты `:shared` видны.
- [ ] detekt/ktlint зелёные при `maxIssues: 0`; легаси `:shared` — в
      `shared/detekt-baseline.xml` (baseline только сокращается, детали —
      раздел Detekt в `AGENTS.md`).
- [ ] Имена тестов в snake_case без backticks.
