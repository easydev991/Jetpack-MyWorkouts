package com.myworkouts.ui.screens.exercisepicker

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExpandedFullScreenSearchBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SearchBarDefaults
import androidx.compose.material3.SearchBarState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberSearchBarState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.myworkouts.R
import com.myworkouts.domain.model.Exercise
import com.myworkouts.ui.icons.ExerciseIcon
import com.myworkouts.ui.state.ExercisePickerUiState
import com.myworkouts.ui.viewmodel.ExercisePickerViewModel
import kotlinx.coroutines.launch

/** Ключ элемента кнопки «Создать упражнение» в `LazyColumn` (не id упражнения). */
private const val CREATE_EXERCISE_ITEM_KEY = "create_exercise_button"

/**
 * Экран выбора упражнения (exercise-picker-screen, design D6): VM-обёртка
 * — подписка на состояние, состояние поиска и синхронизация запроса, вся
 * верстка — в [ExercisePickerScreenContent].
 *
 * Полноэкранный поиск (design D6): состояние `SearchBarState` коллапсировано,
 * открывается action-«лупой» TopAppBar; каждое изменение текста поля
 * уходит в `ExercisePickerViewModel.onQueryChange` (текст поля — источник
 * истины, обратной записи в поле из `uiState.query` нет).
 *
 * @param viewModel ViewModel с каталогом и поисковым запросом
 * @param onExerciseClick Выбор упражнения — id выбранной строки
 * @param onCreateExerciseClick Кнопка «Создать упражнение» — экран создания
 * @param onBackClick Тап стрелки «назад» в TopAppBar — возврат на форму
 * @param modifier внешний модификатор
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ExercisePickerScreen(
    viewModel: ExercisePickerViewModel,
    onExerciseClick: (Long) -> Unit,
    onCreateExerciseClick: () -> Unit,
    onBackClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val uiState by viewModel.uiState.collectAsState()
    val searchBarState = rememberSearchBarState()
    val textFieldState = rememberTextFieldState()

    LaunchedEffect(textFieldState) {
        snapshotFlow { textFieldState.text.toString() }
            .collect(viewModel::onQueryChange)
    }

    ExercisePickerScreenContent(
        state =
            ExercisePickerScreenState(
                uiState = uiState,
                searchBarState = searchBarState,
                textFieldState = textFieldState,
                onExerciseClick = onExerciseClick,
                onCreateExerciseClick = onCreateExerciseClick,
                onBackClick = onBackClick
            ),
        modifier = modifier
    )
}

/**
 * Test/Preview-state для [ExercisePickerScreenContent]: данные
 * [ExercisePickerUiState] плюс состояния поиска и колбэки. UI-тесты и
 * превью передают готовый state без ViewModel (образец —
 * [com.myworkouts.ui.screens.exercises.ArchivedExercisesState]).
 */
internal data class ExercisePickerScreenState(
    val uiState: ExercisePickerUiState,
    val searchBarState: SearchBarState,
    val textFieldState: TextFieldState,
    val onExerciseClick: (Long) -> Unit = {},
    val onCreateExerciseClick: () -> Unit = {},
    val onBackClick: () -> Unit = {}
)

/**
 * Контент экрана выбора: `Scaffold` с `TopAppBar` (стрелка «назад»,
 * action-«лупа» — открывает полноэкранный поиск) и список каталога;
 * поверх — полноэкранный поиск (результаты + та же кнопка создания,
 * пустой результат — «Ничего не найдено» и кнопка по центру, design D6).
 *
 * Используется для превью без ViewModel (design Decision 3, change
 * `entry-create-screen`); UI-тесты подключаются задачей 3.6.
 *
 * @param state Данные экрана и колбэки (см. [ExercisePickerScreenState])
 * @param modifier внешний модификатор
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ExercisePickerScreenContent(
    state: ExercisePickerScreenState,
    modifier: Modifier = Modifier
) {
    Scaffold(
        modifier = modifier,
        // System nav bar inset уже учтён NavigationBar в RootScreen —
        // только горизонтальные insets (паттерн ArchivedExercisesScreen).
        contentWindowInsets = WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal),
        topBar = {
            val scope = rememberCoroutineScope()
            TopAppBar(
                // Заголовок = существующий ключ поля формы «Упражнение»
                // (design D9, нового ключа нет).
                title = { Text(stringResource(R.string.entry_field_exercise)) },
                navigationIcon = {
                    IconButton(onClick = state.onBackClick) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = stringResource(R.string.back)
                        )
                    }
                },
                actions = {
                    // «Лупа» — единственная точка входа в поиск (spec
                    // «Android — «лупа» открывает полноэкранный поиск»).
                    IconButton(
                        onClick = { scope.launch { state.searchBarState.animateToExpanded() } }
                    ) {
                        Icon(
                            imageVector = Icons.Filled.Search,
                            contentDescription = stringResource(R.string.search)
                        )
                    }
                }
            )
        }
    ) { paddingValues ->
        ExerciseCatalogList(state = state, contentPadding = paddingValues)
    }

    ExerciseSearchOverlay(state = state)
}

/**
 * Полноэкранный поиск: поле с «назад»/очисткой (`InputField`), под ним —
 * те же списки, что в свёрнутом состоянии (design D6: переиспользование
 * строк и кнопки основного списка). Диалог сам обрабатывает системный
 * «назад» — коллапсирует состояние поиска.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ExerciseSearchOverlay(state: ExercisePickerScreenState) {
    val scope = rememberCoroutineScope()
    val inputField = @Composable {
        SearchBarDefaults.InputField(
            textFieldState = state.textFieldState,
            searchBarState = state.searchBarState,
            onSearch = { scope.launch { state.searchBarState.animateToCollapsed() } },
            placeholder = { Text(stringResource(R.string.search)) },
            leadingIcon = {
                IconButton(
                    onClick = { scope.launch { state.searchBarState.animateToCollapsed() } }
                ) {
                    Icon(
                        imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                        contentDescription = stringResource(R.string.back)
                    )
                }
            },
            trailingIcon = {
                // Очистка — только при непустом запросе (a11y «Очистить»,
                // design D10).
                if (state.textFieldState.text.isNotEmpty()) {
                    IconButton(onClick = state.textFieldState::clearText) {
                        Icon(
                            imageVector = Icons.Filled.Clear,
                            contentDescription = stringResource(R.string.clear)
                        )
                    }
                }
            }
        )
    }

    ExpandedFullScreenSearchBar(state = state.searchBarState, inputField = inputField) {
        ExerciseCatalogList(
            state = state,
            contentPadding = PaddingValues(vertical = 8.dp),
            modifier = Modifier.fillMaxSize()
        )
    }
}

/**
 * Список каталога (сворнутое состояние и результаты поиска — общие строки,
 * design D6): строки «иконка + название + галочка текущего выбора» с
 * `key = { it.id }`, последним элементом — кнопка «Создать упражнение»
 * с отступом системной панели навигации (`navigationBarsPadding`).
 * Пустой результат — «Ничего не найдено» и кнопка по центру (spec
 * «Android — пустой результат по центру экрана»). До первой эмиссии
 * Room (`isLoaded = false`) контент не рисуется: пустой каталог в
 * `initialValue` stateIn — ещё не «пустой результат».
 */
@Composable
private fun ExerciseCatalogList(
    state: ExercisePickerScreenState,
    contentPadding: PaddingValues,
    modifier: Modifier = Modifier
) {
    if (!state.uiState.isLoaded) return
    if (state.uiState.exercises.isEmpty()) {
        Box(
            modifier =
                modifier
                    .fillMaxSize()
                    .padding(contentPadding),
            contentAlignment = Alignment.Center
        ) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp),
                modifier = Modifier.padding(16.dp)
            ) {
                Text(
                    text = stringResource(R.string.search_no_results),
                    style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                CreateExerciseButton(onClick = state.onCreateExerciseClick)
            }
        }
    } else {
        LazyColumn(
            modifier = modifier.fillMaxSize(),
            contentPadding = contentPadding
        ) {
            items(state.uiState.exercises, key = { it.id }) { exercise ->
                ExercisePickerRow(
                    exercise = exercise,
                    isSelected = exercise.id == state.uiState.selectedExerciseId,
                    onExerciseClick = state.onExerciseClick
                )
            }
            item(key = CREATE_EXERCISE_ITEM_KEY) {
                CreateExerciseButton(
                    onClick = state.onCreateExerciseClick,
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            // Экран не-таб: NavigationBar снизу скрыт, кнопка
                            // — последний элемент списка и без отступа
                            // прижимается к нижней грани. Отступ системной
                            // панели навигации — как у «Сохранить» форм
                            // (SaveBottomBar); общий для результатов поиска.
                            .navigationBarsPadding()
                            .padding(horizontal = 16.dp, vertical = 8.dp)
                )
            }
        }
    }
}

/**
 * Строка упражнения: иконка по правилам [ExerciseIcon] (24dp, без tint,
 * без описания — design D10), название, галочка текущего выбора с a11y
 * «Выбрано». Озвучивается названием — иконка без описания.
 */
@Composable
private fun ExercisePickerRow(
    exercise: Exercise,
    isSelected: Boolean,
    onExerciseClick: (Long) -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier =
            modifier
                .fillMaxWidth()
                .clickable { onExerciseClick(exercise.id) }
                .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        ExerciseIcon(iconNumber = exercise.iconNumber)
        Text(
            text = exercise.name,
            style = MaterialTheme.typography.bodyLarge,
            modifier = Modifier.weight(1f)
        )
        if (isSelected) {
            Icon(
                imageVector = Icons.Filled.Check,
                contentDescription = stringResource(R.string.exercise_selected),
                tint = MaterialTheme.colorScheme.primary
            )
        }
    }
}

/**
 * Кнопка «Создать упражнение» — общая для основного списка и результатов
 * поиска (design D6): контурная, с иконкой «+», на всю ширину.
 */
@Composable
private fun CreateExerciseButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    OutlinedButton(onClick = onClick, modifier = modifier.fillMaxWidth()) {
        Icon(imageVector = Icons.Filled.Add, contentDescription = null)
        Spacer(Modifier.size(ButtonDefaults.IconSpacing))
        Text(stringResource(R.string.create_exercise))
    }
}
