import org.gradle.api.tasks.testing.Test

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
        // Промежуточный JVM-набор для java.*-хвоста домена (design D1):
        // androidMain его наследует, iosMain — нет (собирает только commonMain).
        // shortcut: здесь живёт java.*-хвост домена — 6 файлов статистики
        // (java.time) и 2 use-case'а бэкапа (java.io); в фазе 2 переезжает
        // в commonMain на kotlinx-datetime/kotlinx-io.
        val jvmDomain by creating {
            dependsOn(commonMain)
        }
        val androidMain by getting {
            dependsOn(jvmDomain)
        }

        commonMain.dependencies {
            implementation(libs.kotlinx.serialization.json)
            implementation(libs.kotlinx.coroutines.core)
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
    // задаём каталоги всех наборов явно; commonTest появится только в 4.1 —
    // отсутствующий каталог детектится как NO-SOURCE и таск скипается (design D6).
    source.setFrom(
        "src/commonMain/kotlin",
        "src/jvmDomain/kotlin",
        "src/androidMain/kotlin",
        "src/iosMain/kotlin",
        "src/commonTest/kotlin"
    )
}

tasks.withType<Test> {
    // Пока нет ни одного теста (commonTest — 4.1), пустой :shared:testAndroidHostTest
    // не должен валить make test — паттерн app/build.gradle.kts.
    // shortcut: :shared пока без тестов (commonTest = задача 4.1, отложена
    // на фазу 2 решением владельца), снять флаг при добавлении commonTest.
    failOnNoDiscoveredTests = false
}
