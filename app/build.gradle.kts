import org.gradle.api.tasks.testing.Test
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.google.services)
    alias(libs.plugins.firebase.crashlytics)
    alias(libs.plugins.ktlint)
    alias(libs.plugins.detekt)
}

// Секреты подписи (docs/deployment.md, «Секреты для подписи»): .secrets/secrets.properties
// загружается make-целью _load_secrets из приватного репозитория
// android-secrets. KEYSTORE_FILE обязателен — его записывает _load_secrets
// из $(APP_NAME); отсутствие означает сломанное окружение.
val secretsProperties = Properties()
val secretsPropertiesFile = rootProject.file(".secrets/secrets.properties")
if (secretsPropertiesFile.exists()) {
    secretsPropertiesFile.inputStream().use { secretsProperties.load(it) }
}

android {
    namespace = "com.myworkouts"
    compileSdk {
        version =
            release(37) {
                minorApiLevel = 2
            }
    }

    defaultConfig {
        applicationId = "com.myworkouts"
        minSdk = 26
        targetSdk = 37
        versionCode = project.findProperty("VERSION_CODE")?.toString()?.toInt() ?: 1
        versionName = project.findProperty("VERSION_NAME")?.toString() ?: "1.0.0"

        // Кастомный раннер full-stack UI-тестов: ставит флаг in-memory БД
        // до создания приложения (change in-memory-ui-tests, design D2).
        testInstrumentationRunner = "com.myworkouts.MyWorkoutsTestRunner"
    }

    // Флейворы дистрибуции: без суффиксов applicationId/versionName — один
    // package для всех каналов. RUSTORE_FEATURES —
    // компайл-тайм-гейт для кнопок «Оценить приложение»/«Поделиться
    // приложением» (more-screen). Каналы — docs/deployment.md.
    flavorDimensions += "distribution"
    productFlavors {
        create("github") {
            buildConfigField("Boolean", "RUSTORE_FEATURES", "false")
        }
        create("rustore") {
            buildConfigField("Boolean", "RUSTORE_FEATURES", "true")
        }
    }

    signingConfigs {
        create("release") {
            // KEYSTORE_FILE всегда приходит из .secrets/secrets.properties —
            // его записывает _load_secrets из $(APP_NAME) (см. Makefile). Отсутствие —
            // сломанное окружение: падаем с понятной ошибкой вместо молчаливого fallback.
            val keystoreFile =
                checkNotNull(secretsProperties["KEYSTORE_FILE"] as? String) {
                    "KEYSTORE_FILE не задан в .secrets/secrets.properties — запустите make (подтяните секреты) и повторите"
                }
            val keystorePassword = secretsProperties["KEYSTORE_PASSWORD"] as? String ?: ""
            val keyAlias = secretsProperties["KEY_ALIAS"] as? String ?: "upload"
            val keyPassword = secretsProperties["KEY_PASSWORD"] as? String ?: ""

            storeFile = rootProject.file(keystoreFile)
            storePassword = keystorePassword
            this.keyAlias = keyAlias
            this.keyPassword = keyPassword
        }
    }

    buildTypes {
        debug {
            // Телеметрия выключена в debug (design D5): обе meta-data в
            // манифесте читают один placeholder.
            manifestPlaceholders["crashlyticsCollectionEnabled"] = false
        }
        release {
            // R8: вырезает неиспользуемый код (иначе material-icons-extended
            // добавляет ~4 МБ неиспользуемых иконок в APK).
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = signingConfigs.getByName("release")
            manifestPlaceholders["crashlyticsCollectionEnabled"] = true
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }

    // Схемы Room переехали в shared/schemas (move-data 2.2: Room-классы в
    // commonMain, KSP :shared экспортирует JSON туда) — каталог в assets
    // androidTest: без них MigrationTestHelper не найдёт JSON для
    // createDatabase/runMigrationsAndValidate (custom-categories, задача 1.3)
    sourceSets {
        getByName("androidTest").assets.directories += "$rootDir/shared/schemas"
    }

    lint {
        // Обновление версий зависимостей — отдельный процесс, не линтер:
        // «доступна новая версия» — шум, в гейт не входит
        disable += listOf("GradleDependency", "NewerVersionAvailable", "AndroidGradlePluginVersion")
        warningsAsErrors = true
    }
}

dependencies {
    // Домен переезжает в :shared (add-shared-module 3.2/3.3, пакеты сохранены —
    // design D2): зависимость подключена заранее, чтобы переезд шёл без правок
    // build-файлов :app.
    implementation(project(":shared"))
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.material.icons.core)
    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.viewmodel.ktx)
    // DataStore переехал в commonMain :shared (задача 3.1): в main-класспасе
    // app datastore-типов больше нет; остаётся только для JVM-тестов
    // (4 теста строят DataStore через PreferenceDataStoreFactory)
    testImplementation(libs.androidx.datastore.preferences)
    implementation(libs.kotlinx.coroutines.android)
    // Сигнатуры бэкап-стримов :shared — kotlinx.io Sink/Source (задача 2.3):
    // implementation-зависимость :shared наружу не экспортируется, VM оборачивает
    // SAF-стримы asSink()/asSource() сам; симметрично kotlinx-datetime (задача 3.1)
    implementation(libs.kotlinx.io.core)
    // Сигнатуры статистики :shared — kotlinx LocalDate/Instant/TimeZone (задача 3.1):
    // implementation-зависимость :shared наружу не экспортируется, конвертации
    // на границе вызова (design D3) :app делает сам; симметрично kotlinx-io-core (задача 2.3)
    implementation(libs.kotlinx.datetime)
    implementation(libs.androidx.navigation.compose)
    // Room-runtime в рантайме :app не нужен — его тянет :shared своей
    // implementation-зависимостью (move-data 4.1); в :app остаётся только для
    // тестов: JVM-тест репозитория импортирует room-API (заглушка
    // useWriterConnection), androidTest строит БД через androidx.room.Room
    testImplementation(libs.androidx.room.runtime)
    implementation(libs.kotlinx.serialization.json)
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.crashlytics)
    implementation(libs.firebase.analytics)
    // SDK RuStore Review — только flavor rustore (design D7): github-вариант
    // компилируется без SDK; артефакт идёт с flavor-репозитория из
    // settings.gradle.kts (FAIL_ON_PROJECT_REPOS запрещает репозиторий здесь).
    // add(...) вместо акцессора: AGP 9 не генерирует типизированный
    // flavor-акцессор rustoreImplementation в Kotlin DSL (Unresolved reference).
    add("rustoreImplementation", libs.rustore.review)
    testImplementation(libs.junit)
    testImplementation(libs.junit.jupiter)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.mockk)
    // Эталонная реализация org.json для JVM unit-тестов: в android.jar это
    // заглушки, бросающие "not mocked" (app-data-screen, design Decision 1).
    testImplementation(libs.org.json)
    testRuntimeOnly(libs.junit.platform.launcher)
    // BOM обязан дублироваться: констрейнты implementation до androidTest-класспаса
    // не доходят, без этого ui-test-junit4 разрешается без версии (Gradle sync warning
    // «declared multiple times» — ложное срабатывание IDE)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.espresso.core)
    androidTestImplementation(libs.androidx.junit)
    androidTestImplementation(libs.androidx.room.runtime)
    androidTestImplementation(libs.androidx.room.testing)
    // JUnit-правило LeakCanary: валит тест при подтверждённых утечках (make memory-check)
    androidTestImplementation(libs.leakcanary.android.instrumentation)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
    debugImplementation(libs.androidx.compose.ui.tooling)
    // Авто-инициализация LeakCanary через manifest merge, свой init-код не нужен
    debugImplementation(libs.leakcanary.android)

    constraints {
        // room-testing (androidTest) требует kotlinx-serialization >= 1.8.1
        // (иначе AbstractMethodError в MigrationTestHelper), но consistent
        // resolution AGP подтягивает версии из main-графа, где
        // lifecycle-viewmodel-savedstate резолвит 1.7.3. Constraint в main
        // поднимает согласованную версию; сами библиотеки в main не попадают.
        implementation(libs.kotlinx.serialization.json)
        implementation(libs.kotlinx.serialization.core)
    }
}

detekt {
    config.setFrom(files("../config/detekt/detekt.yml"))
    buildUponDefaultConfig = true
    allRules = false
    // Дефолтные globs detekt покрывают только src/main и src/test —
    // задаём каталоги всех наборов явно (flavor-наборы и androidTest
    // иначе не анализируются вовсе).
    source.setFrom(
        "src/main/java",
        "src/github/java",
        "src/rustore/java",
        "src/test/java",
        "src/testRustore/java",
        "src/androidTest/java"
    )
}

tasks.withType<Test> {
    useJUnitPlatform()
    // Страховка: пустой набор обнаруженных тестов (вариант без тестов или
    // фильтр без совпадений) не должен красить сборку; в :app тесты
    // присутствуют — флаг срабатывает только в вырожденных прогонах.
    failOnNoDiscoveredTests = false
}

tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile> {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}
