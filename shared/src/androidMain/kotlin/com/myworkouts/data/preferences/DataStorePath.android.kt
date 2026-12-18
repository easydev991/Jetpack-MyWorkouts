package com.myworkouts.data.preferences

import androidx.datastore.preferences.preferencesDataStoreFile
import com.myworkouts.data.db.PlatformContext
import okio.Path
import okio.Path.Companion.toOkioPath
import java.io.File
import java.util.UUID

/**
 * Имя temp-каталога DataStore — одно на процесс (design D2): top-level
 * `lazy`-делегат потокобезопасен по умолчанию, UUID исключает коллизию
 * путей параллельных процессов.
 */
private val testDataStoreDirName: String by lazy { "datastore-test-" + UUID.randomUUID() }

/**
 * Android-actual: в production — `filesDir/datastore/<name>.preferences_pb`,
 * ровно путь бывшего delegate-синглтона `preferencesDataStore` (задача 3.1,
 * design D5); конверсия java.io.File → okio.Path для common-оверлоада
 * фабрики.
 *
 * В инструментальном androidTest-прогоне (задача 2.2, design D1/D2) при
 * наличии property `myworkouts.testDatastore` возвращает temp-файл
 * `cacheDir/datastore-test-<UUID>/<name>.preferences_pb`. Property —
 * имя-флаг: значение не читается, важен лишь факт наличия; ставит её
 * до `Application.onCreate` раннер `MyWorkoutsTestRunner` (`:app`,
 * androidTest) — перекрёстная ссылка на него в KDoc раннера. Имя
 * temp-каталога одно на процесс — [testDataStoreDirName]; суффикс
 * `preferences_pb` — как у `preferencesDataStoreFile`. Литерал property
 * дословно дублируется в раннере: public-константа в `:shared` не
 * заводится (design D1 — постоянная публичная тестовая точка в прод-API
 * не нужна), дрейф ключа ловит файловый гвард.
 */
internal actual fun preferencesDataStorePath(
    context: PlatformContext,
    name: String
): Path =
    if (System.getProperty("myworkouts.testDatastore") != null) {
        File(context.cacheDir, "$testDataStoreDirName/$name.preferences_pb").toOkioPath()
    } else {
        context.preferencesDataStoreFile(name).toOkioPath()
    }
