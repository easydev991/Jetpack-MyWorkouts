---
name: kmp-migrations
description: >
  Правила миграций Room KMP в :shared (Jetpack-MyWorkouts): смена схемы,
  экспорт JSON, пара Migration+MigrationTest, AutoMigration vs ручная
  Migration, prepopulate стандартного набора. Использовать при любом
  изменении схемы БД (entities, DAO, индексы, версии).
---

# kmp-migrations — миграции Room KMP в `:shared`

## Контекст

Room KMP в `shared/src/commonMain/kotlin/…/data/db/`: `WorkoutDatabase`
(`@ConstructedBy` + expect-конструктор), миграция 3→4 на
SQLiteConnection-оверлоадах. Активная схема — version 4 (проверено 19.11.2026).

## Правила (следуй при любом изменении схемы)

1. **Смена схемы — bump `version` + коммит экспортированного JSON**
   из `shared/schemas/` (KSP-аргумент `room.schemaLocation` —
   `shared/build.gradle.kts`; androidTest-ассеты `:app` редиректнуты
   на этот каталог).
2. **`Migration` коммитится в паре с `MigrationTest`** (androidTest
   `:app` — в `:shared` androidTest source set нет; `MigrationTestHelper`,
   зависимость `room-testing` подключена) —
   миграция без теста не принимается.
3. **Простые изменения** (колонка/таблица/индекс без перестройки
   данных) — предпочитать `@AutoMigration`.
4. **Мок-юнит-тесты SQL миграций запрещены** (`verify { execSQL }`
   с relaxed) — не ловят синтаксические ошибки; только интеграционный
   тест через `MigrationTestHelper`.
5. **Без подходящей миграции Room при открытии бросает
   `IllegalStateException`** — каждая новая версия требует явной
   декларации миграции: `addMigrations(...)` для ручных `Migration`,
   `autoMigrations = [...]` в `@Database` для `@AutoMigration`.
6. **Prepopulate стандартного набора** — при первом создании БД
   (тот же список используется и в `deleteAllData`; паритет —
   `StandardExercises` + `standardCategories`: упражнения —
   expect/actual (шаблон в commonMain, локальный резолв — actual),
   категории — commonMain-константа).

## Verification checklist

- [ ] `version` в `WorkoutDatabase` поднята, JSON схемы закоммичен
- [ ] `Migration` (или `@AutoMigration`) + `MigrationTest` в одном коммите
- [ ] Нет мок-тестов миграций с relaxed-verify
- [ ] Prepopulate-список согласован с `deleteAllData`
