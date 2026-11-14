# Proposal

## Why

Первый шаг порта на iOS по принятому сценарию (`.zcode/plans/kmp-ios-port.md`,
локальный план, не tracked в git; решение
владельца от 14.11.2026): домен уже очищен от Android-зависимостей (этапы
1–9 плана де-андроидизации, guard зелёный), стек KMP-ready — но код домена
физически живёт в `:app` и «переносимым» является только на бумаге. Нужен
компилируемый общий модуль, чтобы commonMain стал реальностью и последующие
фазы (kotlinx-datetime, Room KMP) имели место, куда переезжать.

## What Changes

- Новый KMP-модуль `:shared` (таргеты android + ios), домен переезжает из
  `:app` в `shared/src/commonMain/kotlin/...` **без изменения пакетов**
  (`com.myworkouts.domain.*`) — импорты в `:app` не правятся.
- Чистая от `java.*` часть домена (модели, порты, `EntryValidator`,
  `BackupFileDto`, `BackupException`, enum'ы периодов, `RecordsMode`,
  `ReviewMilestoneDecider`) — в `commonMain`; JVM-хвост (6 файлов
  статистики с `java.time`, 2 use-case'а бэкапа с `java.io`) — в
  промежуточный JVM-набор, недоступный iOS-таргету (переезд в `commonMain`
  — фаза 2, `kotlinx-datetime`/`kotlinx-io`).
- Тесты: commonTest-кейсы DTO бэкапа (round-trip + толерантный парсинг) —
  не в этой фазе, переносятся на фазу 2 (парсер бэкапа будет переписан;
  прецедент — design D4 с golden-тестами); golden-тесты экспорта
  (`org.json`) остаются JVM (org.json не имеет iOS-артефакта);
  существующие JVM-тесты домена остаются в `:app` (видят `:shared` через
  classpath).
- Guard чистоты домена обновляется под новые пути: `DomainPurityTest`
  (`findDomainDir` — пути скана) и `.githooks/pre-commit` (regex доменных
  путей расширяется на `shared/src/(commonMain|jvmDomain)/.../domain/`);
  Makefile `guard_domain` не меняется (запускает тот же unit-тест).
  Правка guard'а коммитится до переезда — порядок коммитов существенен
  (обоснование: design.md D5).
- `:app` подключает `:shared` как зависимость; гейты `make format/lint/test`
  покрывают новый модуль (ktlint, detekt, JVM-прогоны).
- Поведение Android-приложения не меняется, формат файла бэкапа не меняется
  (golden-тесты + androidTest зелёные).

## Capabilities

### New Capabilities

- нет: изменение структурное (раскладка модулей и source sets), поведение
  системы не меняется — ни одна capability не затрагивается.

### Modified Capabilities

- нет: формат бэкапа, репозиторий, экраны и навигация не меняются.
  Опущено через `skip_specs: true` в `.openspec.yaml` (zero-delta change
  обязан выставлять этот флаг — `openspec validate` отвергает change
  без него; см. шаблонный комментарий «Modified Capabilities»).

## Impact

- `settings.gradle.kts` — include `:shared`.
- Новый `shared/build.gradle.kts` — `org.jetbrains.kotlin.multiplatform` +
  `com.android.library` (AGP 9.5.1), namespace `com.myworkouts.shared`,
  compileSdk 37, minSdk 26 (как в `:app`), JVM toolchain 17; плагины
  ktlint и detekt (тот же `config/detekt/detekt.yml`, лимит не
  повышается) и плагин/зависимость kotlinx-serialization,
  kotlinx-coroutines.
- `app/build.gradle.kts` — `implementation(project(":shared"))`.
- `screenshot-tests/build.gradle.kts` — `implementation(project(":shared"))`
  (тест-модуль — второй потребитель домена; обоснование: design.md D2).
- Переезд 33 файлов `app/src/main/java/com/myworkouts/domain/` (8 JVM-хвост
  → промежуточный набор, остальные → commonMain).
- `app/src/test/java/com/myworkouts/domain/DomainPurityTest.kt` — новые
  пути скана (старые — опционально, до конца переезда);
  `.githooks/pre-commit` — regex доменных путей (рецепт `guard_domain`
  не меняется).
- `Makefile` — `lint`/`format`: detekt для `:shared` в дополнение к
  `app:detekt` (корневого detekt-таска нет — плагин в корневом
  `build.gradle.kts` объявлен `apply false`); `test`: задача
  `test :shared:testAndroidHostTest` в `run_tests` (вариантной
  `testDebugUnitTest` single-variant KMP-плагин AGP 9 не создаёт —
  проверено dry-run; bare `test` внутри `:shared` не гарантирован —
  KMP + android-таргет); второй прогон `scripts/test_report.py` по
  `shared/build/test-results` — не в этой фазе, вместе с commonTest-кейсами
  DTO переносится на фазу 2.
- `AGENTS.md` — структура проекта (раздел `:shared`).
- Dependent: последующие openspec-change фаз 2–3 (`kotlinx-datetime`,
  `kotlinx-io`, Room KMP) переезжают в готовый `commonMain`.
