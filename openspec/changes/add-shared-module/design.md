# Design

## Context

Мотивация — в proposal.md. Технический расклад (проверено по коду):

- `app/src/main/java/com/myworkouts/domain/` — 33 файла; **8 тянут
  `java.*`**: 6 статистики с `java.time` (`ComputeStreaks`,
  `ComputeHeatmapLevels`, `ComputeExerciseRecords`, `ComputeCategoryStats`,
  `VisiblePeriods`, `StatsWindow` — в них же объявлены модельные классы с
  `LocalDate` в публичном API) и 2 use-case'а бэкапа с `java.io`
  (`InputStream`/`OutputStream` в сигнатурах opener-лямбд). Остальные 25 —
  KMP-чистые (guard `DomainPurityTest` зелёный, счётчики 14.11.2026).
- `BackupFileDto` чист полностью (kotlinx-serialization); use-case'ы бэкапа
  чисты, кроме `java.io` в типах opener-лямбд.
- Стек: Kotlin 2.4.21, AGP 9.5.1, kotlinx-serialization 1.12.0,
  coroutines 1.11.0; `:app` — minSdk 26, compileSdk 37 (блок AGP 9),
  JVM toolchain 17, flavors github/rustore.
- `settings.gradle.kts` — `:app` + `:screenshot-tests`.

## Goals / Non-Goals

**Goals:**

- `:shared` компилируется на android + ios таргетах; iOS-таргет собирает
  KMP-чистую часть домена уже в этой фазе.
- Переезд домена без правки импортов в `:app` (пакеты сохраняются).
- Гейты `make format/lint/test` и pre-commit guard работают после переезда.

**Non-Goals:**

- Миграции `java.time`/`java.io` (фаза 2), Room/DataStore в commonMain
  (фаза 3), iOS-конверт (Xcode-проект), публикация XCFramework/SPM.
- Перенос JVM-тестов домена и androidTest в `:shared` — они остаются в
  `:app` и работают через classpath.
- Изменение поведения Android-приложения или формата бэкапа.

## Decisions

**D1 — раскладка source sets: `commonMain` + промежуточный JVM-набор.**
В `:shared`: `commonMain` (25 чистых файлов) → intermediate source set
`jvmDomain` (8 `java.*`-файлов, `dependsOn(commonMain)`) →
`androidMain.dependsOn(jvmDomain)`; `iosMain` НЕ зависит от `jvmDomain` —
iOS собирает только чистую часть. Альтернатива «весь домен в commonMain
сразу» отклонена: `java.time`/`java.io` не компилируются на Native —
миграция их на `kotlinx-*` и есть фаза 2. Альтернатива «JVM-хвост оставить
в `:app`» отклонена: расщепляет пакет `com.myworkouts.domain.*` между двумя
модулями и заставляет guard сканировать два корня.

**D2 — пакеты не меняются.** Файлы переезжают в
`shared/src/commonMain/kotlin/com/myworkouts/domain/...` (и
`shared/src/jvmDomain/kotlin/...`) с теми же пакетами — `:app` правится
только удалением файлов и добавлением зависимости; `:screenshot-tests` —
добавлением той же зависимости: тест-модуль импортирует
`com.myworkouts.domain.model.BackupEntry` (`ScreenshotsTest`), а
`implementation`-зависимость `:app` наружу не экспортируется.
Альтернатива «новый пакет `com.myworkouts.shared.domain`» отклонена:
сотни правок импортов ради нуля функциональной пользы.
Факт (ревью): D2 допускает одно санкционированное владельцем исключение
(эскалация воркфлоу 14.11.2026) — однострочная правка `RecordsScreen.kt`
(локальный `val comment` вместо прямого smart cast: cross-module smart
cast по свойству из `:shared` невозможен в Kotlin; поведение не менялось).

**D3 — android-таргет `:shared` как библиотека.** Плагины
`com.android.library` (AGP 9.5.1) + `org.jetbrains.kotlin.multiplatform`;
namespace `com.myworkouts.shared`, minSdk 26 — как у `:app`; JVM toolchain
17. `:app` — `implementation(project(":shared"))`. Альтернатива «чистый
kotlin("jvm")-модуль» отклонена: не даёт iOS-таргета, следующая фаза
вынудила бы переделывать.

**D4 — тесты: commonTest для DTO, golden остаются JVM.** В `commonTest`
(`kotlin.test`) — round-trip и толерантный парсинг `BackupFileDto` (чистый,
kotlinx-serialization multiplatform). Факт (решение владельца 14.11.2026):
commonTest-кейсы DTO переносятся на фазу 2 (парсер будет переписан),
в этом change не выполняются — D4 фиксирует целевой дизайн, а не объём
этого change'а. Golden-тесты экспорта с эталонным
`org.json` остаются в `:app` (`org.json` — JVM-only, в этом его ценность
независимого эталона); существующие JVM-тесты домена и статистики остаются
в `app/src/test` — видят `:shared` через classpath, но только public API:
app, app-тесты и androidTest — не friend-модули `:shared`, `internal`
после переезда оттуда невидим. Поэтому internal-декларации домена, на
которые ссылается `:app`, `app/src/test` или `app/src/androidTest`, при
переезде становятся public (правило зафиксировано в задачах 3.2/3.3):
`buildBackupJson`/`parseBackupJson`/`BackupFileContent` (BackupFileDto.kt),
`StatsPeriod.window` (зовут `OverviewUiState`/`OverviewViewModel`/
`StatsScreen` и androidTest `StatsScreenTest`), compute-функции
статистики (`computeStreaks`, `computeHeatmapLevels`,
`computeCategoryStats`(+Windows), `percentOf`, `computeExerciseRecords`),
`visibleStatsPeriods`/`visibleActivityPeriods` (зовут `OverviewViewModel`
и `VisiblePeriodsTest`),
`mergeBackup` (зовут из `app/src/test` —
`ImportBackupUseCaseTest`) и `entryDay` (зовут `OverviewViewModel`);
`BackupMergeResult` — public как тип возврата public-`mergeBackup`
(public-сигнатура не может выставлять internal-тип);
`HEATMAP_THRESHOLDS` без внешних ссылок — остаётся internal. Это не расширение API наружу приложения:
формат бэкапа и чистые вычисления — и есть API `:shared`; перенос
golden-тестов в `:shared` дороже (JUnit 5 + mockk + импорт
`com.myworkouts.crash.NoopCrashReporter` из app-слоя). Замечание к плану:
формулировка «golden-тесты в commonTest» из `.zcode/plans/kmp-ios-port.md`
не исполнима
буквально — зафиксировано как JVM-остаются.

**D5 — guard сканирует оба набора `:shared`, правка коммитится до
переезда.** `DomainPurityTest`
остаётся в `app/src/test` (JUnit 5, ничего не знает о KMP): `findDomainDir`
ищет `shared/src/commonMain/kotlin/com/myworkouts/domain` и
`shared/src/jvmDomain/kotlin/com/myworkouts/domain`, старые app-пути —
опционально, пока существуют (ошибка — только если не найден ни один):
коммит guard-правки зелёный и до переезда (сканирует старые пути), и
после (сканирует новые); без опциональных старых путей коммит guard-правки
красил бы `make test` (новые пути ещё пусты), а коммит переезда без
обновлённого guard блокируется хуком («Каталог domain/ не найден»).
Makefile `guard_domain` не меняется (запускает тот же unit-тест).
Обновляется `.githooks/pre-commit`: regex
`^app/src/(main|test)/java/com/myworkouts/domain/` расширяется на
`shared/src/(commonMain|jvmDomain)/.../domain/` — старые пути
сохраняются, чтобы deletion'ы коммита переезда матчились и guard
срабатывал. Без правки хука последующие доменные коммиты в `shared/`
молча пропускают guard (regex не матчится) — правка входит в объём
фазы. Существующий shortcut-комментарий в хуке описывает смежную, но
другую дыру (застейдженное нарушение при исправленном дереве) и
обещает index-based скан «после переезда», который эта фаза не
исполняет — задача 2.2 обновляет комментарий под новый regex, а
index-based скан прямо фиксируется как решение вне фазы. Альтернатива
«перенести guard в `:shared`» отклонена: JUnit 5 и тест-инфраструктура
живут в `:app`.
Факт (ревью): пункты 1–3 Migration Plan сведены обязательным сквошем
воркфлоу в один коммит (257ce1a) — revert-гранулярность выше (скелет и
guard+хук отдельно от переезда) фактически недостижима; при планировании
фазы 2 отдельная гранулярность отката — либо отдельный change, либо
прогон без сквоша. История не переписывается.

**D6 — гейты покрывают `:shared`.** `make test` → unit-тесты обоих модулей:
корневой `test` (покрывает `:app`) + явная `:shared:testAndroidHostTest`
(вариантной `testDebugUnitTest` single-variant KMP-плагин AGP 9 не создаёт
— проверено dry-run в 1.1/1.3); bare `test` внутри `:shared` не
гарантирован (KMP + android-таргет — фиксируется в верификации 1.1 через
`:shared:tasks`, фолбэк — вариантные задачи). Отчёт `scripts/test_report.py` — вторым прогоном по
`shared/build/test-results` (сейчас `run_tests` читает только
`app/build/test-results` — Makefile:44-56); прогон подключается в
задаче 4.1, вместе с первыми тестами `:shared` (4.1 отложена на фазу 2 —
решением владельца 14.11.2026): до того тестов в
модуле нет, на пустом Test-таске Gradle XML не пишет, а скрипт на
каталоге без XML завершается exit 1 (scripts/test_report.py:16-19) —
в 1.3 отчёт остаётся только по `app/build/test-results`.
`make lint` → `ktlintCheck` —
корневой, покрывает `:shared` при подключённом в нём плагине ktlint, и
detekt с тем же `config/detekt/detekt.yml` на обоих; лимит `maxIssues: 5`
не повышается. Корневого detekt-таска нет (плагин в корневом
`build.gradle.kts` — `apply false`), а `lint`/`format` зовут явный
`app:detekt` (Makefile:180,190) — их рецепты расширяются явно:
`app:detekt` → `app:detekt :shared:detekt` (аналогично
autoCorrect-прогон в `format`); bare `detekt` в цели `check`
(Makefile:200) резолвится по имени во всех проектах и после
подключения плагина к `:shared` (задача 1.1) подхватывает
`:shared:detekt`. Нюанс, без которого оба пути — слепая зона: bare
`detekt` без настройки сканирует только
`src/main/{java,kotlin}`/`src/test/{java,kotlin}` (дефолт detekt,
docs gettingstarted/gradle), а в KMP-раскладке `:shared` таких
каталогов нет — гейт молча отсканировал бы ноль файлов. Поэтому в 1.1
detekt-extension `:shared` задаёт `source.setFrom(...)` по всем
наборам, включая commonTest (каталог появится только в 4.1 — detekt
на пустом наборе не падает, NO-SOURCE-скип; без включения после 4.1
`make lint` не линтил бы commonTest, тогда как в `:app` дефолтные
globs detekt покрывают и `src/test`; фолбэк — per-source-set
таски плагина:
`detektCommonMainSourceSet`, `detektJvmDomainSourceSet`, …), а
верификация 1.3 включает негативную проверку seeded-нарушением —
иначе «без ошибок» не отличить от «ничего не сканировал». Альтернатива
«detekt только для `:app`» отклонена: слепая зона в новом модуле.

**D7 — iOS-таргеты без фреймворков.** Настраиваются `iosArm64` +
`iosSimulatorArm64` (без `iosX64` — Intel-симуляторы не используются);
экспорт XCFramework/SPM — iOS-конверт, не здесь.

## Risks / Trade-offs

- [Android-таргет через KMP добавляет complexity сборки vs чистый JVM-модуль]
  → компенсируется фазой 3: Room KMP переезжает сюда же, переделки не будет;
  гейт — верификации задач 1.1–1.3: `:shared:assemble` +
  `:shared:compileKotlinIosSimulatorArm64`, `make test`, `make lint`.
- [Промежуточный `jvmDomain` — временное решение до фазы 2] → в KDoc модуля
  `shortcut:`-комментарий: что и когда переезжает; счётчики — в
  `.zcode/plans/kmp-ios-port.md` (локальный план, не tracked).
- [Сплит-брейн домена: часть в commonMain, часть в jvmDomain] → guard
  сканирует оба набора (D5), запрещённые префиксы те же — дрейф невозможен.
- [AGP 9.5.1 + KMP android target — нестандартная связка] → первый прогон
  скелета выявит конфликты плагинов до переезда файлов; откат — revert
  коммита скелета.
- [Флейворы `:app` при зависимости от библиотеки без flavors] → стандартный
  сценарий (screenshot-tests уже живет так); `github`/`rustore` не трогаются.

## Migration Plan

1. Скелет `:shared` (пустой, компилируется, гейты зелёные) — отдельный
   коммит; откат — revert без последствий для `:app`.
2. Guard и хук: `DomainPurityTest` (новые наборы + опциональные старые
   пути) и regex pre-commit — отдельный коммит до переезда (порядок
   коммитов существенен — обоснование в D5).
3. Переезд чистой части домена + JVM-хвоста (один коммит или два — по
   объёму; раздельный порядок валиден, потому что смена internal →
   public у backup-деклараций едет в том же коммите, что их файлы —
   D4/задача 3.2, иначе `:app` с оставшимися до следующего шага
   use-case'ами бэкапа не компилируется); `:app` удаляет файлы
   (зависимость от `:shared` уже стоит с задачи 1.2);
   `:screenshot-tests` — добавляет зависимость от `:shared`.
4. commonTest для DTO — отложен на фазу 2 (решение владельца
   14.11.2026, задача 4.1); полный гейт: `make format && make lint && make
   test` + `compileGithubDebugAndroidTestKotlin` +
   `:screenshot-tests:assemble` + полный `make android-test`
   (интеграционные тесты бэкапа и репозитория тянут переезженные
   классы).
5. Доки: `AGENTS.md` (структура), статус в `.zcode/plans/kmp-ios-port.md`.

Rollback: до пункта 3 — revert предыдущих коммитов фазы; после — revert
коммитов переезда (пакеты не менялись, `:app` восстанавливается из git
без конфликтов).

## Open Questions

Нет — решения зафиксированы (D1–D7); раскладка фаз и формат запуска —
принятые решения владельца от 14.11.2026.
