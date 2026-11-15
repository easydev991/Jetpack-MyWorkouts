package com.myworkouts.data.preferences

import androidx.datastore.preferences.preferencesDataStoreFile
import com.myworkouts.data.db.PlatformContext
import okio.Path
import okio.Path.Companion.toOkioPath

/**
 * Android-actual: `filesDir/datastore/<name>.preferences_pb` — ровно путь
 * бывшего delegate-синглтона `preferencesDataStore` (задача 3.1, design D5),
 * конверсия java.io.File → okio.Path для common-оверлоада фабрики.
 */
internal actual fun preferencesDataStorePath(
    context: PlatformContext,
    name: String
): Path = context.preferencesDataStoreFile(name).toOkioPath()
