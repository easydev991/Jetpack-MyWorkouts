package com.myworkouts.data.preferences

import com.myworkouts.data.db.PlatformContext
import com.myworkouts.data.db.documentDirectoryPath
import okio.Path
import okio.Path.Companion.toPath

/**
 * iOS-actual: файл DataStore — в документной директории (NSDocumentDirectory,
 * по образцу [com.myworkouts.data.db.workoutDatabaseBuilder]; пользователей
 * iOS-версии нет — путь свободный, design D5). Суффикс `.preferences_pb` —
 * симметрично Android-делегату. Temp-ветка для androidTest-прогонов
 * (задача 2.2, design D1/D2) — только Android-тестовая, iOS-путь не меняется.
 */
internal actual fun preferencesDataStorePath(
    context: PlatformContext,
    name: String
): Path = "$documentDirectoryPath/$name.preferences_pb".toPath()
