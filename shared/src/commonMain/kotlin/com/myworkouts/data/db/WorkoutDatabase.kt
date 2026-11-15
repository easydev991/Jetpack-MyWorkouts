package com.myworkouts.data.db

import androidx.room.ConstructedBy
import androidx.room.Database
import androidx.room.RoomDatabase
import androidx.room.RoomDatabaseConstructor
import androidx.room.migration.Migration
import androidx.sqlite.SQLiteConnection
import androidx.sqlite.execSQL
import kotlin.time.Clock

/**
 * Room-база данных приложения: каталог упражнений, записи о выполнении
 * и категории.
 *
 * Версия `4` (в `2` добавилась колонка `exercises.is_archived` —
 * exercises-archive Decision 1: bump вместо миграции; в `3` — колонка
 * `exercises.icon_number`, exercise-icon-mvp Decision 1; в `4` — таблица
 * `categories` с prepopulate пяти стандартных, custom-categories
 * Decision 5), экспорт схемы в `shared/schemas/` включён через
 * `ksp { arg("room.schemaLocation", ...) }` — JSON-схема коммитится
 * в репо.
 *
 * Изменения схемы — через `Migration`, зарегистрированные в
 * `addMigrations(...)`: при расхождении версий файла и схемы без
 * подходящей миграции Room бросает `IllegalStateException` при открытии,
 * файл не трогается (fail fast вместо тихой потери данных).
 *
 * Создание БД — платформенно-нейтральное (design D3): builder строит
 * expect/actual [workoutDatabaseBuilder], конфигурацию (prepopulate-callback
 * и миграции) навешивает [WorkoutDatabaseFactory]; KMP-поверхность —
 * `@ConstructedBy` + [WorkoutDatabaseConstructor] (actual'ы для
 * android- и iOS-таргетов генерирует Room KSP2).
 */
@Database(
    entities = [ExerciseEntity::class, ExerciseEntryEntity::class, CategoryEntity::class],
    version = 4,
    exportSchema = true
)
@ConstructedBy(WorkoutDatabaseConstructor::class)
abstract class WorkoutDatabase : RoomDatabase() {
    abstract fun exerciseDao(): ExerciseDao

    abstract fun exerciseEntryDao(): ExerciseEntryDao

    abstract fun categoryDao(): CategoryDao

    companion object {
        /**
         * Имя файла БД в директории приложения.
         */
        const val DATABASE_NAME: String = "workout_database"

        /**
         * Версия БД до миграции v3 → v4 — последняя с колонкой
         * `exercises.icon_number` (exercise-icon-mvp Decision 1).
         */
        private const val MIGRATION_3_4_FROM = 3

        /**
         * Версия БД после миграции v3 → v4 — добавлена таблица
         * `categories` (custom-categories, design Decision 5).
         */
        private const val MIGRATION_3_4_TO = 4

        /**
         * Миграция v3 → v4 (custom-categories, design Decision 5): таблица
         * `categories` (DDL — копия createSql из экспортированной схемы
         * `shared/schemas/…/4.json`, включая DEFAULT 0 у флагов), unique-индекс
         * `name` + индекс `created_at`, INSERT пяти стандартных категорий из
         * [standardCategories] с единым `created_at` — стабильная сортировка
         * по `name COLLATE NOCASE`. Рукописная, а не `@AutoMigration`:
         * требуется INSERT данных стандартного набора.
         *
         * DDL — plain `execSQL`; значения категорий — через prepare/bind/step
         * (у общего SQLiteConnection нет execSQL с bind-args). Ручная транзакция
         * не нужна: room-runtime оборачивает migrate в
         * «BEGIN EXCLUSIVE TRANSACTION … END TRANSACTION».
         */
        val MIGRATION_3_4: Migration =
            object : Migration(MIGRATION_3_4_FROM, MIGRATION_3_4_TO) {
                override fun migrate(db: SQLiteConnection) {
                    db.execSQL(
                        "CREATE TABLE IF NOT EXISTS `categories` (" +
                            "`id` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, " +
                            "`name` TEXT NOT NULL, " +
                            "`color_argb` INTEGER NOT NULL, " +
                            "`is_custom` INTEGER NOT NULL DEFAULT 0, " +
                            "`is_archived` INTEGER NOT NULL DEFAULT 0, " +
                            "`created_at` INTEGER NOT NULL)"
                    )
                    db.execSQL(
                        "CREATE UNIQUE INDEX IF NOT EXISTS `index_categories_name` " +
                            "ON `categories` (`name`)"
                    )
                    db.execSQL(
                        "CREATE INDEX IF NOT EXISTS `index_categories_created_at` " +
                            "ON `categories` (`created_at`)"
                    )
                    val now = Clock.System.now().toEpochMilliseconds()
                    insertStandardCategories(db, now)
                }
            }

        /**
         * Prepopulate стандартного набора при первом создании БД: Room
         * вызывает [Callback.onCreate] только при первом создании файла,
         * поэтому стандартный каталог появляется вместе с БД. `internal` —
         * callback навешивает на builder общая фабрика
         * [WorkoutDatabaseFactory] (design D3).
         *
         * Названия резолвятся до регистрации callback'а (он не имеет доступа
         * к платформенному контексту, design.md Decision 4):
         * `standardExercises(...)` возвращает готовые записи «название +
         * категория + тип измерения», которые замыкаются в callback.
         *
         * @param standardExercises Готовые записи для prepopulate
         *   (см. `standardExercises`)
         */
        internal fun seedCallback(standardExercises: List<StandardExercise>): Callback =
            object : Callback() {
                override fun onCreate(db: SQLiteConnection) {
                    super.onCreate(db)
                    seedStandardData(db)
                }

                /**
                 * Вставляет стандартный набор — 13 упражнений и 5 категорий —
                 * чистыми statement'ами без ручной транзакции: room-runtime
                 * оборачивает onCreate в «BEGIN EXCLUSIVE TRANSACTION …
                 * END TRANSACTION»; у общего SQLiteConnection нет
                 * beginTransaction. Значения — через prepare/bind/step
                 * (execSQL без bind-args). Имена упражнений резолвятся до
                 * регистрации callback'а (замыкание на [standardExercises]);
                 * категории — константы [standardCategories] (custom-categories,
                 * спека category-data: предзаполнение в той же транзакции).
                 */
                private fun seedStandardData(db: SQLiteConnection) {
                    val now = Clock.System.now().toEpochMilliseconds()
                    standardExercises.forEach { exercise ->
                        db
                            .prepare(
                                "INSERT INTO exercises " +
                                    "(name, category, is_custom, comment, created_at, measured_by, icon_number) " +
                                    "VALUES (?, ?, 0, NULL, ?, ?, ?)"
                            ).use { statement ->
                                statement.bindText(index = 1, value = exercise.name)
                                statement.bindText(index = 2, value = exercise.category)
                                statement.bindLong(index = 3, value = now)
                                statement.bindText(index = 4, value = exercise.measuredBy.name)
                                if (exercise.iconNumber != null) {
                                    statement.bindLong(index = 5, value = exercise.iconNumber.toLong())
                                } else {
                                    statement.bindNull(index = 5)
                                }
                                statement.step()
                            }
                    }
                    insertStandardCategories(db, now)
                }
            }

        /**
         * Вставляет пять стандартных категорий с единым `created_at` —
         * стабильная сортировка по `name COLLATE NOCASE`. Общий код для
         * prepopulate (callback создания) и [MIGRATION_3_4].
         */
        private fun insertStandardCategories(
            db: SQLiteConnection,
            now: Long
        ) {
            standardCategories.forEach { category ->
                db
                    .prepare(
                        "INSERT INTO categories " +
                            "(name, color_argb, is_custom, is_archived, created_at) " +
                            "VALUES (?, ?, 0, 0, ?)"
                    ).use { statement ->
                        statement.bindText(index = 1, value = category.name)
                        statement.bindLong(index = 2, value = category.colorArgb.toLong())
                        statement.bindLong(index = 3, value = now)
                        statement.step()
                    }
            }
        }
    }
}

// actual'ы для android- и iOS-таргетов генерирует Room KSP2 (прецедент
// спайка 1.2); actual-декларации в androidMain/iosMain в коде не пишутся
@Suppress("NO_ACTUAL_FOR_EXPECT")
expect object WorkoutDatabaseConstructor : RoomDatabaseConstructor<WorkoutDatabase>
