package com.myworkouts.data.db

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

/**
 * DAO записей о выполнении.
 *
 * `@Update` обновляет сущность как есть: `modifiedAt` DAO не вычисляет —
 * репозиторий выставляет его через `data class.copy()` до вызова (design.md
 * Decision 5, tasks 3.2/5.3). FK на `exercises.id` определён в entity,
 * Room выбрасывает SQLite-исключение при попытке вставить запись с
 * несуществующим `exerciseId` — это спецификация сценария «Ссылка на
 * несуществующее упражнение», который ловится репозиторием через try/catch.
 */
@Dao
interface ExerciseEntryDao {
    /** Вставляет новую запись. FK-конфликт бросает SQLite-исключение. */
    @Insert(onConflict = OnConflictStrategy.ABORT)
    suspend fun insert(entity: ExerciseEntryEntity): Long

    /** Обновляет существующую запись по `id`. */
    @Update
    suspend fun update(entity: ExerciseEntryEntity)

    /** Возвращает запись по идентификатору или `null`, если не найдена. */
    @Query("SELECT * FROM exercise_entries WHERE id = :id")
    suspend fun getById(id: Long): ExerciseEntryEntity?

    /**
     * Реактивный поток полной записи по `id` (entry-edit-mode iOS-клиента):
     * полный [ExerciseEntryEntity] — в отличие от проекции
     * [EntryListItemWithExerciseEntity] включает `created_at` и
     * `exercise_id`, нужные updateEntry и предзаполнению формы. Эмиссия на
     * каждое изменение записи; несуществующий id — `null`-эмиссия.
     */
    @Query("SELECT * FROM exercise_entries WHERE id = :id")
    fun observeById(id: Long): Flow<ExerciseEntryEntity?>

    /**
     * Базовый реактивный JOIN-запрос записей на каталог упражнений
     * (design Decision 1): широкая проекция
     * [EntryListItemWithExerciseEntity] — 9 колонок строки списка плюс
     * `exercise_id`, категория, тип измерения и комментарий упражнения
     * для расчётов обзора. Сортировка — по `date DESC` (новые первыми).
     * `created_at` в проекцию не включается. Сужение до нужного домену
     * вида — в репозитории: [EntryListItemWithExerciseEntity.toListItem]
     * и [EntryListItemWithExerciseEntity.toEntryWithExercise]. Построчный
     * поток деталей — [observeEntryRowById] (workout-entry-detail-screen,
     * design Decision 2) с единой копией SQL, чтобы она не дрейфовала
     * при эволюции схемы.
     *
     * Чеклист при смене схемы: проекция из 13 колонок (`id`,
     * `exerciseId`, `exerciseName`, `iconNumber`, `category`,
     * `measuredBy`, `exerciseComment`, `sets`, `reps`, `durationSec`,
     * `weightKg`, `comment`, `date`) дублируется в
     * [observeEntryRowById] — новые/переименованные колонки вносить
     * синхронно в оба запроса.
     */
    @Query(
        "SELECT e.id AS id, " +
            "e.exercise_id AS exerciseId, " +
            "x.name AS exerciseName, " +
            "x.icon_number AS iconNumber, " +
            "x.category AS category, " +
            "x.measured_by AS measuredBy, " +
            "x.comment AS exerciseComment, " +
            "e.sets AS sets, " +
            "e.reps AS reps, " +
            "e.duration_sec AS durationSec, " +
            "e.weight_kg AS weightKg, " +
            "e.comment AS comment, " +
            "e.date AS date " +
            "FROM exercise_entries e " +
            "JOIN exercises x ON x.id = e.exercise_id " +
            "ORDER BY e.date DESC"
    )
    fun observeEntryRows(): Flow<List<EntryListItemWithExerciseEntity>>

    /**
     * Реактивная строка записи по идентификатору
     * (workout-entry-detail-screen, design Decision 2): та же широкая
     * JOIN-проекция, что в [observeEntryRows], SQL скопирован 1-в-1 с
     * `WHERE e.id = :id` и без `ORDER BY` (одна строка — сортировка не
     * нужна). Несуществующий id → пустой результат запроса, который
     * репозиторий маппит в `null`-эмиссию.
     *
     * Чеклист при смене схемы: проекция из 13 колонок синхронна с
     * [observeEntryRows] — изменения проекции вносить в оба запроса.
     */
    @Query(
        "SELECT e.id AS id, " +
            "e.exercise_id AS exerciseId, " +
            "x.name AS exerciseName, " +
            "x.icon_number AS iconNumber, " +
            "x.category AS category, " +
            "x.measured_by AS measuredBy, " +
            "x.comment AS exerciseComment, " +
            "e.sets AS sets, " +
            "e.reps AS reps, " +
            "e.duration_sec AS durationSec, " +
            "e.weight_kg AS weightKg, " +
            "e.comment AS comment, " +
            "e.date AS date " +
            "FROM exercise_entries e " +
            "JOIN exercises x ON x.id = e.exercise_id " +
            "WHERE e.id = :id"
    )
    fun observeEntryRowById(id: Long): Flow<EntryListItemWithExerciseEntity?>

    /** Удаляет запись по идентификатору. Отсутствующий id — успех без эффекта. */
    @Query("DELETE FROM exercise_entries WHERE id = :id")
    suspend fun deleteById(id: Long)

    /**
     * Разовый снимок всех записей — для экспорта и дедупликации импорта
     * (app-data-screen, design Decision 6).
     */
    @Query("SELECT * FROM exercise_entries")
    suspend fun getAll(): List<ExerciseEntryEntity>

    /**
     * Упорядоченный снимок истории записей одного упражнения
     * (entry-prefilled-reps-and-duration, design Decision D1): новые
     * первыми — `date DESC`, тай-брейк записей с одинаковым моментом
     * выполнения — `created_at DESC` (позже созданная важнее). «Последняя
     * запись» упражнения — первый элемент; из того же снимка без второго
     * запроса выводится статистика веса для предзаполнения.
     */
    @Query(
        "SELECT * FROM exercise_entries WHERE exercise_id = :id " +
            "ORDER BY date DESC, created_at DESC"
    )
    suspend fun historyForExercise(id: Long): List<ExerciseEntryEntity>

    /**
     * Массовая вставка подготовленных записей внутри транзакции `importData`
     * (app-data-screen, design Decision 6).
     */
    @Insert(onConflict = OnConflictStrategy.ABORT)
    suspend fun insertAll(entities: List<ExerciseEntryEntity>)

    /**
     * Удаляет все записи. Только внутри транзакций массовых операций
     * (app-data-screen, design Decision 6).
     */
    @Query("DELETE FROM exercise_entries")
    suspend fun deleteAll()

    /**
     * Количество записей, ссылающихся на упражнение с `id`
     * (edit-delete-exercise, tasks §1.5, design Decision 8): pre-check
     * FK перед `deleteExercise`, чтобы не зависеть от парсинга текста
     * SQLite-исключения. `0` — можно удалять, `>0` — есть записи.
     */
    @Query("SELECT COUNT(*) FROM exercise_entries WHERE exercise_id = :id")
    suspend fun countByExerciseId(id: Long): Int

    /**
     * Реактивный список id упражнений с ненулевым числом записей
     * (edit-delete-exercise, tasks §1.5, design Decision 8). Источник
     * для `WorkoutDataRepository.exerciseIdsWithLinkedEntries()` —
     * pre-check FK на тапе «Удалить» в каталоге.
     */
    @Query("SELECT exercise_id FROM exercise_entries GROUP BY exercise_id")
    fun observeExerciseIdsWithLinkedEntries(): Flow<List<Long>>
}
