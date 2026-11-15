package com.myworkouts.data.db

/**
 * Платформенно-нейтральная фабрика [WorkoutDatabase] (design D3): единая
 * точка конфигурации БД — prepopulate-callback ([WorkoutDatabase.seedCallback])
 * и миграции ([WorkoutDatabase.MIGRATION_3_4]) — над платформенным builder'ом
 * [workoutDatabaseBuilder]. Вход для composition root `:app` и
 * androidTest-фикстур (tasks 2.2).
 */
object WorkoutDatabaseFactory {
    /**
     * Файловая БД приложения: prepopulate стандартного набора при первом
     * создании файла и регистрация миграций.
     *
     * @param context Контекст приложения (androidMain — `applicationContext`
     *   берёт actual-builder, иначе Room ругнётся на утечку при уничтожении
     *   Activity)
     * @param standardExercises Готовые записи для prepopulate
     */
    fun create(
        context: PlatformContext,
        standardExercises: List<StandardExercise>
    ): WorkoutDatabase =
        workoutDatabaseBuilder(
            context,
            WorkoutDatabase.DATABASE_NAME,
            inMemory = false
        ).addCallback(WorkoutDatabase.seedCallback(standardExercises))
            .addMigrations(WorkoutDatabase.MIGRATION_3_4)
            .build()

    /**
     * In-memory-вариант [create] для инструментальных тестов: та же настройка
     * и prepopulate, но без файла на диске — тесты не затирают данные
     * приложения на устройстве. Без addMigrations — тесты создают свежую БД
     * текущей версии (асимметрия с [create] сохранена).
     */
    fun createInMemory(
        context: PlatformContext,
        standardExercises: List<StandardExercise>
    ): WorkoutDatabase =
        workoutDatabaseBuilder(
            context,
            WorkoutDatabase.DATABASE_NAME,
            inMemory = true
        ).addCallback(WorkoutDatabase.seedCallback(standardExercises))
            .build()
}
