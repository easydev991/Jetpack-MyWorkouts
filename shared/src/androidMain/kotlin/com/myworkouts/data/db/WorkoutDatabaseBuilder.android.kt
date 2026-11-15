package com.myworkouts.data.db

import androidx.room.Room
import androidx.room.RoomDatabase

/**
 * Android-actual [workoutDatabaseBuilder]: классические Context-overloads
 * Room; имя файла резолвится в каталог databases приложения
 * ([WorkoutDatabase.DATABASE_NAME] — путь существующих пользователей не
 * меняется). `applicationContext` — иначе Room ругнётся на утечку при
 * уничтожении Activity.
 */
actual fun workoutDatabaseBuilder(
    context: PlatformContext,
    name: String,
    inMemory: Boolean
): RoomDatabase.Builder<WorkoutDatabase> =
    if (inMemory) {
        Room.inMemoryDatabaseBuilder(
            context.applicationContext,
            WorkoutDatabase::class.java
        )
    } else {
        Room.databaseBuilder(
            context.applicationContext,
            WorkoutDatabase::class.java,
            name
        )
    }
