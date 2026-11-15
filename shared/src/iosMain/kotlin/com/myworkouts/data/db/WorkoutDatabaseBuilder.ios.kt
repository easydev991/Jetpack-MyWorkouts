package com.myworkouts.data.db

import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.sqlite.driver.bundled.BundledSQLiteDriver
import kotlinx.cinterop.ExperimentalForeignApi
import platform.Foundation.NSDocumentDirectory
import platform.Foundation.NSFileManager
import platform.Foundation.NSUserDomainMask

/**
 * iOS-actual [workoutDatabaseBuilder]: файл БД — в документной директории
 * (NSDocumentDirectory; пользователей iOS-версии пока нет — путь свободный,
 * как у DataStore в design D5), без расширения — симметрично Android
 * ([WorkoutDatabase.DATABASE_NAME]). Драйвер — [BundledSQLiteDriver]
 * (нативный SQLite, зашитый в бинарник iOS — design D2): Room сам его не
 * выбирает, без setDriver открытие БД падает.
 */
actual fun workoutDatabaseBuilder(
    context: PlatformContext,
    name: String,
    inMemory: Boolean
): RoomDatabase.Builder<WorkoutDatabase> {
    val builder =
        if (inMemory) {
            Room.inMemoryDatabaseBuilder<WorkoutDatabase>()
        } else {
            Room.databaseBuilder<WorkoutDatabase>(
                name = "$documentDirectoryPath/$name"
            )
        }
    return builder.setDriver(BundledSQLiteDriver())
}

/** Путь документной директории приложения (NSDocumentDirectory); общий с data/preferences (preferencesDataStorePath). */
@OptIn(ExperimentalForeignApi::class)
internal val documentDirectoryPath: String
    get() {
        val documentDirectory =
            NSFileManager.defaultManager.URLForDirectory(
                directory = NSDocumentDirectory,
                inDomain = NSUserDomainMask,
                appropriateForURL = null,
                create = false,
                error = null
            )
        // URLForDirectory/path возвращают null при системном сбое —
        // падаем сразу с понятной ошибкой, а не с NPE глубже по стеку
        return requireNotNull(requireNotNull(documentDirectory).path) {
            "Не удалось получить путь документной директории (NSDocumentDirectory)"
        }
    }
