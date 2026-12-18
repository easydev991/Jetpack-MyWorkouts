package com.myworkouts

import android.app.Application
import androidx.test.runner.AndroidJUnitRunner

/**
 * Тестовый раннер androidTest (in-memory-ui-tests, design D2): включает
 * in-memory БД приложения до `Application.onCreate` — полный стек
 * UI-тестов не трогает файл БД на устройстве. Регистрация —
 * `testInstrumentationRunner` в `app/build.gradle.kts` (общий
 * `defaultConfig`, действует на оба flavor). Без Hilt и рефлексии.
 *
 * В той же точке до `super` ставит transport property тестового режима
 * DataStore в `:shared` (hermetic-datastore-tests, design D1):
 * `myworkouts.testDatastore` — имя-флаг, значение property не читается,
 * важен факт наличия. Читает её androidMain-actual
 * `preferencesDataStorePath` из `com.myworkouts.data.preferences` —
 * при наличии уходит в temp-файлы вместо production-пути (design D2).
 * Литерал дословно дублируется в actual: public-константа в `:shared`
 * не заводится (design D1), дрейф ключа ловит файловый гвард.
 *
 * Порядок критичен: флаг БД и property ставятся до `super`, то есть до
 * `onCreate` приложения и его первого касания lazy `database` — БД
 * создаётся сразу in-memory, переключения «на ходу» нет.
 */
class MyWorkoutsTestRunner : AndroidJUnitRunner() {
    override fun callApplicationOnCreate(app: Application) {
        (app as MyWorkoutsApplication).useInMemoryDatabase = true
        System.setProperty("myworkouts.testDatastore", "true")
        super.callApplicationOnCreate(app)
    }
}
