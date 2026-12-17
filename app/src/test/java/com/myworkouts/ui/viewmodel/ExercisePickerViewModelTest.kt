package com.myworkouts.ui.viewmodel

import com.myworkouts.domain.model.BackupEntry
import com.myworkouts.domain.model.Category
import com.myworkouts.domain.model.EntryListItem
import com.myworkouts.domain.model.EntryWithExercise
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseEntry
import com.myworkouts.domain.repository.WorkoutDataRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test

/**
 * Fake [WorkoutDataRepository] для JVM-тестов [ExercisePickerViewModel]:
 * реактивный каталог на `MutableStateFlow`, `exercises(query)` фильтрует
 * по подстроке без учёта регистра с сохранением порядка каталога —
 * контракт репозитория после задачи 1.0 (сортировка — на стороне
 * репозитория, сопоставление подстроки — Kotlin). Остальные операции —
 * заглушки: VM экрана выбора их не вызывает.
 */
private class FakePickerRepository(
    catalog: List<Exercise>
) : WorkoutDataRepository {
    /** Полный каталог в порядке репозитория (уже отсортирован). */
    val catalogFlow = MutableStateFlow(catalog)

    override fun exercises(query: String): Flow<List<Exercise>> =
        catalogFlow.map { all -> all.filter { it.name.contains(query, ignoreCase = true) } }

    override suspend fun addExercise(exercise: Exercise): Result<Long> = Result.success(1L)

    override suspend fun updateExercise(exercise: Exercise): Result<Unit> = Result.success(Unit)

    override suspend fun getExercise(id: Long): Result<Exercise?> = Result.success(null)

    override fun exerciseIdsWithLinkedEntries(): Flow<Set<Long>> = MutableStateFlow(emptySet())

    override suspend fun setArchived(
        id: Long,
        isArchived: Boolean
    ): Result<Unit> = Result.success(Unit)

    override fun archivedExercises(): Flow<List<Exercise>> = MutableStateFlow(emptyList())

    override fun hasArchived(): Flow<Boolean> = MutableStateFlow(false)

    override suspend fun addEntry(entry: ExerciseEntry): Result<Long> = Result.success(1L)

    override suspend fun updateEntry(entry: ExerciseEntry): Result<Unit> = Result.success(Unit)

    override suspend fun getEntry(id: Long): Result<ExerciseEntry?> = Result.success(null)

    override suspend fun deleteEntry(id: Long): Result<Unit> = Result.success(Unit)

    override suspend fun deleteExercise(id: Long): Result<Unit> = Result.success(Unit)

    override fun entries(): Flow<List<EntryListItem>> = MutableStateFlow(emptyList())

    override fun entryById(id: Long): Flow<EntryListItem?> = flowOf(null)

    override fun entriesWithExercise(): Flow<List<EntryWithExercise>> = MutableStateFlow(emptyList())

    override suspend fun getAllExercises(): Result<List<Exercise>> = Result.success(catalogFlow.value)

    override suspend fun getAllEntries(): Result<List<ExerciseEntry>> = Result.success(emptyList())

    override suspend fun exerciseHistory(exerciseId: Long): Result<List<ExerciseEntry>> = Result.success(emptyList())

    override suspend fun addCategory(
        name: String,
        colorArgb: Int
    ): Result<Category> = Result.success(Category(id = 0L, name = name.trim(), colorArgb = colorArgb, isCustom = true))

    override suspend fun updateCategory(
        id: Long,
        newName: String,
        colorArgb: Int
    ): Result<Unit> = Result.success(Unit)

    override suspend fun deleteCategory(id: Long): Result<Unit> = Result.success(Unit)

    override suspend fun setCategoryArchived(
        id: Long,
        isArchived: Boolean
    ): Result<Unit> = Result.success(Unit)

    override fun categories(): Flow<List<Category>> = MutableStateFlow(emptyList())

    override fun archivedCategories(): Flow<List<Category>> = MutableStateFlow(emptyList())

    override fun categoryNamesWithLinkedExercises(): Flow<Set<String>> = MutableStateFlow(emptySet())

    override suspend fun getAllCategories(): Result<List<Category>> = Result.success(emptyList())

    override suspend fun importData(
        categories: List<Category>,
        exercises: List<Exercise>,
        entries: List<BackupEntry>
    ): Result<Unit> = Result.success(Unit)

    override suspend fun deleteAllData(): Result<Unit> = Result.success(Unit)
}

/**
 * Unit-тесты для [ExercisePickerViewModel].
 *
 * Подписка на `uiState` — через `backgroundScope` (запускает
 * WhileSubscribed), значения читаются синхронно через `.value` после
 * `advanceUntilIdle` (образец — `EntryCreateViewModelTest`).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class ExercisePickerViewModelTest {
    private lateinit var testDispatcher: TestDispatcher

    @BeforeEach
    fun setUp() {
        testDispatcher = StandardTestDispatcher()
        Dispatchers.setMain(testDispatcher)
    }

    @AfterEach
    fun tearDown() {
        Dispatchers.resetMain()
    }

    /**
     * Каталог в порядке репозитория: пользовательские выше (новые раньше),
     * затем стандартные (тоже новые раньше) — сортировка из SQL
     * `is_custom DESC, created_at DESC, name COLLATE NOCASE`.
     */
    private val catalog =
        listOf(
            pickerExercise(id = 1L, name = "Тяга гантели", isCustom = true, createdAt = 3_000L),
            pickerExercise(id = 2L, name = "Подъём штанги", isCustom = true, createdAt = 2_000L),
            pickerExercise(id = 3L, name = "Отжимания", isCustom = false, createdAt = 1_500L),
            pickerExercise(id = 4L, name = "Подтягивания", isCustom = false, createdAt = 1_000L),
            pickerExercise(id = 5L, name = "Приседания", isCustom = false, createdAt = 500L)
        )

    private fun createRepository(exercises: List<Exercise> = catalog): FakePickerRepository =
        FakePickerRepository(exercises)

    private fun createViewModel(
        repository: WorkoutDataRepository,
        initialSelectedId: Long? = null
    ): ExercisePickerViewModel = ExercisePickerViewModel(repository, initialSelectedId)

    /**
     * Запрос в верхнем регистре с совпадением внутри слова: регистр
     * (кириллица) и позиция подстроки не влияют на результат.
     */
    @Test
    fun query_filters_by_substring_case_insensitive() =
        runTest(testDispatcher) {
            // Given — собранный экран с полным каталогом
            val viewModel = createViewModel(createRepository())
            backgroundScope.launch { viewModel.uiState.collect { } }
            advanceUntilIdle()

            // When — запрос «ПОД» (верхний регистр)
            viewModel.onQueryChange("ПОД")
            advanceUntilIdle()

            // Then — оба упражнения с подстрокой «под» в любом регистре
            assertEquals(
                listOf("Подъём штанги", "Подтягивания"),
                viewModel.uiState.value.exercises
                    .map { it.name },
                "Запрос «ПОД» находит упражнения с подстрокой «под» без учёта регистра"
            )

            // When — повторный запрос «отж» (нижний регистр)
            viewModel.onQueryChange("отж")
            advanceUntilIdle()

            // Then
            assertEquals(
                listOf("Отжимания"),
                viewModel.uiState.value.exercises
                    .map { it.name },
                "Запрос «отж» находит «Отжимания»"
            )
        }

    /** Пустой запрос возвращает полный каталог — в том числе после очистки поля. */
    @Test
    fun empty_query_returns_full_catalog() =
        runTest(testDispatcher) {
            // Given — запрос, сузивший список
            val viewModel = createViewModel(createRepository())
            backgroundScope.launch { viewModel.uiState.collect { } }
            advanceUntilIdle()
            viewModel.onQueryChange("под")
            advanceUntilIdle()

            // When — поле очищено
            viewModel.onQueryChange("")
            advanceUntilIdle()

            // Then — полный каталог
            assertEquals(
                catalog.map { it.name },
                viewModel.uiState.value.exercises
                    .map { it.name },
                "Пустой запрос возвращает полный каталог"
            )
            assertEquals("", viewModel.uiState.value.query, "Запрос в uiState пустой")
        }

    /**
     * VM сохраняет порядок репозитория без пересортировки: пользовательские
     * выше, новые раньше (сортировка — контракт репозитория после задачи 1.0).
     */
    @Test
    fun catalog_keeps_repository_order_custom_first_newer_first() =
        runTest(testDispatcher) {
            // Given — собранный экран с пустым запросом
            val viewModel = createViewModel(createRepository())
            backgroundScope.launch { viewModel.uiState.collect { } }
            advanceUntilIdle()

            // Then — порядок ровно как из репозитория
            assertEquals(
                catalog.map { it.name },
                viewModel.uiState.value.exercises
                    .map { it.name },
                "Порядок каталога сохраняется: пользовательские выше, новые раньше"
            )
        }

    /**
     * Новый инстанс VM = пустой запрос и свежий список: экран создаёт VM
     * на каждую запись в стек (design D1), отдельного сброса не нужно.
     */
    @Test
    fun new_instance_resets_query_and_shows_fresh_catalog() =
        runTest(testDispatcher) {
            // Given — первый инстанс с непустым запросом
            val repository = createRepository()
            val first = createViewModel(repository)
            backgroundScope.launch { first.uiState.collect { } }
            advanceUntilIdle()
            first.onQueryChange("под")
            advanceUntilIdle()

            // When — каталог пополнился новым пользовательским упражнением,
            // экран открыт заново (новая инстанция VM)
            val added = pickerExercise(id = 6L, name = "Подъём гантели", isCustom = true, createdAt = 4_000L)
            repository.catalogFlow.value = listOf(added) + repository.catalogFlow.value
            val second = createViewModel(repository)
            backgroundScope.launch { second.uiState.collect { } }
            advanceUntilIdle()

            // Then — запрос сброшен, список свежий и полный
            assertEquals("", second.uiState.value.query, "Новый инстанс открывается с пустым запросом")
            assertEquals(
                (listOf(added) + catalog).map { it.name },
                second.uiState.value.exercises
                    .map { it.name },
                "Новый инстанс видит свежий каталог целиком"
            )
        }

    /** `initialSelectedId` попадает в uiState — галочка текущего выбора. */
    @Test
    fun initial_selected_id_exposed_in_ui_state() =
        runTest(testDispatcher) {
            // Given — с формы передан id выбранного упражнения
            val viewModel = createViewModel(createRepository(), initialSelectedId = 4L)
            backgroundScope.launch { viewModel.uiState.collect { } }
            advanceUntilIdle()

            // Then
            assertEquals(
                4L,
                viewModel.uiState.value.selectedExerciseId,
                "initialSelectedId попадает в uiState (галочка текущего выбора)"
            )
        }

    /** Без `initialSelectedId` галочки нет. */
    @Test
    fun default_initial_selected_id_is_null() =
        runTest(testDispatcher) {
            // Given — экран открыт с формы без выбора
            val viewModel = createViewModel(createRepository())
            backgroundScope.launch { viewModel.uiState.collect { } }
            advanceUntilIdle()

            // Then
            assertNull(
                viewModel.uiState.value.selectedExerciseId,
                "Без initialSelectedId галочки нет"
            )
        }

    /**
     * До первой эмиссии репозитория `isLoaded` — false: initialValue
     * `stateIn` с пустым списком — не «пустой результат», экран не
     * показывает «Ничего не найдено» до загрузки (иначе пустое состояние
     * мигает на каждом открытии — VM новая на каждую запись в стек).
     */
    @Test
    fun initial_state_not_loaded_until_first_emission() =
        runTest(testDispatcher) {
            // Given — VM без подписки: значение — initialValue
            val viewModel = createViewModel(createRepository())
            assertFalse(
                viewModel.uiState.value.isLoaded,
                "До подписки каталог не считается загруженным"
            )

            // When — экран собран (подписка запускает WhileSubscribed),
            // поток репозитория эмитировал каталог
            backgroundScope.launch { viewModel.uiState.collect { } }
            advanceUntilIdle()

            // Then
            assertTrue(
                viewModel.uiState.value.isLoaded,
                "После первой эмиссии каталог загружен"
            )
        }
}

/** Упражнение каталога с минимальным набором полей для тестов пикера. */
private fun pickerExercise(
    id: Long,
    name: String,
    isCustom: Boolean,
    createdAt: Long
): Exercise =
    Exercise(
        id = id,
        name = name,
        category = "PUSH",
        isCustom = isCustom,
        comment = null,
        createdAt = createdAt
    )
