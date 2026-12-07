import org.jetbrains.kotlin.gradle.plugin.mpp.KotlinNativeTarget
import org.jetbrains.kotlin.gradle.plugin.mpp.apple.XCFramework

plugins {
    alias(libs.plugins.kotlin.multiplatform)
    // Android-таргет через KMP-плагин AGP: с AGP 9.0 com.android.library
    // в KMP-модуле несовместим, конфигурация живёт в androidLibrary-блоке
    // вместо верхнеуровневого android {} (design D3 — с поправкой на AGP 9,
    // https://kotlinlang.org/docs/multiplatform/multiplatform-project-agp-9-migration.html).
    alias(libs.plugins.android.kmp.library)
    // Room KSP2: процессор запускается на android- и iOS-таргетах (задача 1.1, design D2)
    alias(libs.plugins.ksp)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ktlint)
    alias(libs.plugins.detekt)
}

// Фабрика XCFramework регистрирует только assembleSharedKitXCFramework
// (+Debug/Release); в KGP 2.4 имя assembleXCFramework из доки не существует,
// а без алиаса становится неоднозначным (сопоставление по аббревиатурам).
// Алиас сохраняет задокументированную точку вызова change'а
// (design D1/D2, задача 1.2)
val sharedKit = XCFramework("SharedKit")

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

    // SharedKit — статический фреймворк для SwiftUI-приложения
    // (assembleXCFramework → shared/build/XCFrameworks/<конфигурация>,
    // design D1, задача 1.2). export: типы зависимостей в публичном API
    // :shared попадают в ObjC-заголовок только при явном export и только
    // для api-зависимостей — LocalDate/TimeZone статистики и Source/Sink
    // бэкапа нужны вызовам из Swift (6.1/6.3/6.4)
    targets.withType<KotlinNativeTarget>().configureEach {
        binaries.framework {
            baseName = "SharedKit"
            // Динамический фреймворк (embed в бандл из Xcode-проекта):
            // статический архив Kotlin-кода в debug.dylib ломает JIT-бутстрап
            // Xcode Previews (SIGBUS до старта кода приложения) — известный
            // баг KT-77872 (youtrack.jetbrains.com/issue/KT-77872); у эталонов
            // без KMP проблемы нет. Эксперимент 21.11: динамический + embed —
            // превью рендерятся.
            isStatic = false
            sharedKit.add(this)
            export(libs.kotlinx.datetime)
            export(libs.kotlinx.io.core)
            // export (design D1, ios-convert задача 2.3): фабрики
            // CoroutineScope/SupervisorJob/Dispatchers — scope DataStore
            // собирается в composition root Swift-приложения
            export(libs.kotlinx.coroutines.core)
            // export (design D1, ios-convert задача 2.4): SQLiteException —
            // базовый класс операционных исключений репозитория, нужен
            // тестам дискриминации констрейнтов из Swift
            export(libs.androidx.sqlite)
        }
    }

    jvmToolchain(17)

    sourceSets {
        val commonMain by getting
        val androidMain by getting

        commonMain.dependencies {
            implementation(libs.kotlinx.serialization.json)
            // api + export в SharedKit (design D1, ios-convert задача 2.3):
            // фабрики CoroutineScope/SupervisorJob/Dispatchers — типы в
            // публичном API :shared (scope DataStore)
            api(libs.kotlinx.coroutines.core)
            // api + export в SharedKit (design D1): сигнатуры бэкап-стримов
            // (задача 1.4, Source/Sink) — типы в публичном API :shared
            api(libs.kotlinx.io.core)
            // api + export в SharedKit (design D1): сигнатуры статистики
            // (задача 3.1, LocalDate/TimeZone) — типы в публичном API :shared
            api(libs.kotlinx.datetime)
            // Room 2.8.5 — общий KMP API (withTransaction, Callback, Migration
            // на SQLiteConnection-оверлоадах); room-ktx — Android-артефакт
            // совместимости, :shared не нужен (задача 1.1, design D2)
            implementation(libs.androidx.room.runtime)
            // DataStore preferences 1.3.0 — KMP-фабрика createWithPath
            // (okio.Path) в commonMain; android-делегат preferencesDataStore
            // заменён expect/actual-путём над PlatformContext (задача 3.1,
            // design D5); okio подтягивается транзитивно datastore-core
            implementation(libs.androidx.datastore.preferences)
        }

        // Промежуточный iosMain создаёт default hierarchy template — после
        // оценки скрипта (на момент конфигурации наборы iosArm64Main/
        // iosSimulatorArm64Main без промежуточного iosMain), поэтому прямые
        // dependsOn-рёбра и `by getting` здесь не работают. Нативный SQLite,
        // зашитый в бинарник iOS (design D2) — драйвер по умолчанию для
        // expect/actual-фабрики (задача 2.1); на android FrameworkSQLite,
        // артефакт не нужен
        matching { it.name == "iosMain" }.configureEach {
            dependencies {
                implementation(libs.androidx.sqlite.bundled)
                // api + export в SharedKit (design D1, ios-convert задача 2.4):
                // SQLiteException в публичном API репозитория; на android
                // подтягивается транзитивно room-runtime, export'у нужна
                // явная api-зависимость в iosMain
                api(libs.androidx.sqlite)
            }
        }

        val commonTest by getting
        // kotlin("test") — общая для таргетов; версия следует за Kotlin-плагином,
        // запись каталога не нужна (kotlin-test в libs.versions.toml отсутствует)
        commonTest.dependencies {
            implementation(kotlin("test"))
        }
    }
}

// Room-процессор на обоих таргетах: корневые ksp-конфигурации — конвенция
// KSP+KMP (задача 1.1, design D2). Схемы Room экспортируются в shared/schemas
// (@Database в :shared с переезда Room-классов, задача 2.1).
// Конвенция AGENTS.md: первая Migration коммитится в паре с MigrationTest
// (MigrationTestHelper читает JSON отсюда — см. перенос ассетов в задаче 2.2).
dependencies {
    add("kspAndroid", libs.androidx.room.compiler)
    add("kspIosArm64", libs.androidx.room.compiler)
    add("kspIosSimulatorArm64", libs.androidx.room.compiler)
}

ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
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
    // Генераты Room KSP (_Impl) в build/generated не проходят style-правила
    // ktlint и переписывались бы format'ом: KMP-раскладка exposes
    // build/generated в srcDirs source set'а (:app-раскладка для ktlint
    // их не видит). Линтится только рукописный код.
    filter {
        exclude { entry -> entry.file.path.contains("build/generated") }
    }
}

detekt {
    config.setFrom(files("../config/detekt/detekt.yml"))
    // Легаси-находки (LongMethod в BackupFileDtoTest, MaxLineLength в
    // WorkoutDatabaseBuilder.ios.kt) — baseline только сокращается,
    // см. AGENTS.md, раздел Detekt.
    baseline = file("$rootDir/shared/detekt-baseline.xml")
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

// Точная задача-алиас: без неё ./gradlew :shared:assembleXCFramework
// падает с Ambiguous task name (design D1, задача 1.2). Пер-вариантные
// задачи — дев-флоу (make ios-build / лейн screenshots собирают только
// Debug), полный алиас — архивный флоу; sync-задача завершает все три.
tasks.register("assembleXCFramework") {
    dependsOn("assembleSharedKitXCFramework")
    finalizedBy("syncXCFrameworkLayout")
}

tasks
    .matching {
        it.name == "assembleSharedKitDebugXCFramework" || it.name == "assembleSharedKitReleaseXCFramework"
    }.configureEach {
        finalizedBy("syncXCFrameworkLayout")
    }

// KGP пишет xcframework в build/XCFrameworks/{debug,release} (lowercase),
// а project.xcproj ссылается на $(CONFIGURATION) = Debug/Release: на
// регистронезависимой APFS macOS пути сходятся, на case-sensitive ФС
// (CI) сборка Xcode падает. Переименовываем каталоги в регистр конфигураций
// Xcode; идемпотентно (проверка имени) и после UP-TO-DATE сборки.
tasks.register("syncXCFrameworkLayout") {
    val baseDir = layout.buildDirectory.dir("XCFrameworks")
    doLast {
        val base = baseDir.get().asFile
        mapOf("debug" to "Debug", "release" to "Release").forEach { (lower, upper) ->
            val src = File(base, lower)
            if (src.exists() && src.name != upper) {
                val dst = File(base, upper)
                // Регистронезависимая ФС (APFS): оба пути — один физический
                // каталог, Xcode путь $(CONFIGURATION) разрешает сам —
                // «переименование» не нужно (удаление тут снесло бы свежую
                // сборку). Дальше — только регистрозависимые ФС.
                if (src.canonicalFile != dst.canonicalFile) {
                    // Инкрементальный билд: dst остался с прошлого прогона
                    // и непуст — rename(2) на непустой каталог падает
                    // ENOTEMPTY; содержимое src свежесобрано и полностью
                    // его заменяет
                    if (dst.exists()) {
                        dst.deleteRecursively()
                    }
                    check(src.renameTo(dst)) {
                        "Не удалось переименовать $src в $dst"
                    }
                }
            }
        }
    }
}
