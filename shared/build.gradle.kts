plugins {
    alias(libs.plugins.kotlin.multiplatform)
    // Android-таргет через KMP-плагин AGP: с AGP 9.0 com.android.library
    // в KMP-модуле несовместим, конфигурация живёт в androidLibrary-блоке
    // вместо верхнеуровневого android {} (design D3 — с поправкой на AGP 9,
    // https://kotlinlang.org/docs/multiplatform/multiplatform-project-agp-9-migration.html).
    alias(libs.plugins.android.kmp.library)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ktlint)
    alias(libs.plugins.detekt)
}

kotlin {
    androidLibrary {
        namespace = "com.myworkouts.shared"
        compileSdk = 37
        minSdk = 26
        // Новый KMP-плагин по умолчанию отключает host-тесты (unit) — без
        // opt-in JVM unit-тест-задача :shared не создаётся вовсе; с opt-in
        // она именуется :shared:testAndroidHostTest (single-variant плагин,
        // testDebugUnitTest не существует), на ней держатся гейты 1.3/4.1
        // (commonTest исполняется на android-таргете).
        // Документированный opt-in: developer.android.com/kotlin/multiplatform/plugin.
        withHostTest { }
    }

    // iosX64 не подключается — Intel-симуляторы не используются (design D7)
    iosArm64()
    iosSimulatorArm64()

    jvmToolchain(17)

    sourceSets {
        val commonMain by getting
        val androidMain by getting

        commonMain.dependencies {
            implementation(libs.kotlinx.serialization.json)
            implementation(libs.kotlinx.coroutines.core)
            // Раннее подключение (задача 1.4): сигнатуры бэкап-стримов п.2
            // компилируются сразу; в :app задача 2.3 подключит свою
            implementation(libs.kotlinx.io.core)
            // Раннее подключение (задача 3.1): сигнатуры статистики 3.2
            // компилируются сразу на kotlinx-типах; в :app задача 3.1
            // подключит свою (implementation наружу не экспортируется)
            implementation(libs.kotlinx.datetime)
        }

        val commonTest by getting
        // kotlin("test") — общая для таргетов; версия следует за Kotlin-плагином,
        // запись каталога не нужна (kotlin-test в libs.versions.toml отсутствует)
        commonTest.dependencies {
            implementation(kotlin("test"))
        }
    }
}

// Правило имени файла (ktlint standard:filename) отключено для всего
// модуля: файлы домена именованы по операции (ComputeStreaks.kt и т.п.),
// а не по единственному классу — тот же прецедент, что секция
// [app/src/main/**/*.kt] в корневом .editorconfig. additionalEditorconfig,
// а не секция корневого файла: плагин 14.x читает корневой .editorconfig,
// но путь-scoped секции по shared/src/* не срабатывают (проверено 14.2.0),
// nested-файл в каталоге набора тоже не подхватывается.
ktlint {
    additionalEditorconfig = mapOf("ktlint_standard_filename" to "disabled")
}

detekt {
    config.setFrom(files("../config/detekt/detekt.yml"))
    buildUponDefaultConfig = true
    allRules = false
    // KMP-раскладка не покрыта дефолтными globs detekt (src/main/java и т.п.),
    // задаём каталоги всех наборов явно, включая commonTest (задача 1.2 —
    // до появления каталога таск скипается как NO-SOURCE, design D6).
    source.setFrom(
        "src/commonMain/kotlin",
        "src/androidMain/kotlin",
        "src/iosMain/kotlin",
        "src/commonTest/kotlin"
    )
}
