package com.myworkouts.data.preferences

import com.myworkouts.data.db.PlatformContext
import okio.Path

/**
 * expect-путь файла preferences-DataStore с именем [name] (задача 3.1,
 * design D5): androidMain — в production
 * `Context.preferencesDataStoreFile(name)` (`filesDir/datastore/<name>.preferences_pb`
 * — ровно путь бывшего delegate-синглтона), а в инструментальном
 * androidTest-прогоне — temp-файл в `cacheDir` (задача 2.2, design D1/D2);
 * iosMain — документная директория (NSDocumentDirectory; пользователей
 * iOS-версии нет — путь свободный): temp-ветка — только android-тестовая,
 * iOS-путь не меняется. internal: вызывается только companion-фабриками
 * этого модуля — okio.Path не протекает в API :app.
 */
internal expect fun preferencesDataStorePath(
    context: PlatformContext,
    name: String
): Path
