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
 * Порядок критичен: флаг ставится до `super`, то есть до `onCreate`
 * приложения и его первого касания lazy `database` — БД создаётся сразу
 * in-memory, переключения «на ходу» нет.
 */
class MyWorkoutsTestRunner : AndroidJUnitRunner() {
    override fun callApplicationOnCreate(app: Application) {
        (app as MyWorkoutsApplication).useInMemoryDatabase = true
        super.callApplicationOnCreate(app)
    }
}
