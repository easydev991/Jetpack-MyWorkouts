package com.myworkouts.data.db

import androidx.room.RoomDatabase

/**
 * Платформенный строитель [WorkoutDatabase] (design D3) — общая точка
 * над платформенными builder'ами Room; конфигурацию (prepopulate-callback
 * и миграции) навешивает [WorkoutDatabaseFactory].
 *
 * androidMain — `Room.databaseBuilder` / `inMemoryDatabaseBuilder` над
 * `android.content.Context`; iosMain — builder по пути документа
 * (NSDocumentDirectory) + `BundledSQLiteDriver` (нативный SQLite, зашитый
 * в бинарник iOS — design D2).
 *
 * @param context Платформенный контекст ([PlatformContext])
 * @param name Имя файла БД ([WorkoutDatabase.DATABASE_NAME]); при
 *   `inMemory = true` не используется
 * @param inMemory `true` — in-memory БД (инструментальные тесты)
 */
expect fun workoutDatabaseBuilder(
    context: PlatformContext,
    name: String,
    inMemory: Boolean
): RoomDatabase.Builder<WorkoutDatabase>
