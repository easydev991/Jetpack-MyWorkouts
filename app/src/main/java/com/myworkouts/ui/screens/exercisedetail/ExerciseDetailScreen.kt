@file:Suppress("TooManyFunctions")

package com.myworkouts.ui.screens.exercisedetail

import android.content.res.Configuration.UI_MODE_NIGHT_YES
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import com.myworkouts.R
import com.myworkouts.domain.model.AppTheme
import com.myworkouts.domain.model.DeleteExerciseError
import com.myworkouts.domain.model.Exercise
import com.myworkouts.domain.model.ExerciseMeasuredBy
import com.myworkouts.ui.icons.ExerciseIcon
import com.myworkouts.ui.icons.ExerciseIcons
import com.myworkouts.ui.screens.exercises.ExerciseConfirmDialog
import com.myworkouts.ui.state.ExerciseDetailUiState
import com.myworkouts.ui.theme.JetpackMyWorkoutsTheme
import com.myworkouts.ui.util.categoryLabel
import com.myworkouts.ui.util.deleteErrorText
import com.myworkouts.ui.viewmodel.ExerciseDetailViewModel

/**
 * Test/Preview-state для [ExerciseDetailScreenContent]: поля состояния экрана
 * плюс колбэки. UI-тесты и превью передают готовый state без ViewModel —
 * паттерн [com.myworkouts.ui.screens.entrydetail.EntryDetailScreenState].
 */
internal data class ExerciseDetailScreenState(
    val uiState: ExerciseDetailUiState,
    val pendingDelete: Boolean,
    val deleteError: DeleteExerciseError?,
    val onBackClick: () -> Unit = {},
    val onEditClick: () -> Unit = {},
    val onDeleteClick: () -> Unit = {},
    val onDeleteConfirm: () -> Unit = {},
    val onDeleteDismiss: () -> Unit = {},
    val onErrorShown: () -> Unit = {}
)

/**
 * Экран просмотра упражнения (exercise-detail-screen, design D2–D6):
 * `Scaffold` с `TopAppBar` (заголовок «Упражнение», стрелка назад,
 * actions «Изменить»/«Удалить» только кастомному в `Success`) и контент
 * по центру без Card-фона — иконка, название, категория, тип измерения,
 * комментарий в тональном блоке.
 *
 * Состояния — [ExerciseDetailUiState]: `Loading` — пустой контент (до
 * первой эмиссии репозитория), `Success` — детали упражнения, `Error` —
 * заглушка «Упражнение не найдено» (удалено или заархивировано извне).
 *
 * Удаление — трёхшаговое через [ExerciseDetailViewModel]: «Удалить» →
 * [ExerciseDetailViewModel.requestDelete] (пре-чек связанных записей →
 * снекбар или алерт [ExerciseConfirmDialog]), подтверждение →
 * [ExerciseDetailViewModel.confirmDelete] с навигацией назад после
 * успешного удаления. Ошибки удаления — one-shot снекбар (design D6).
 *
 * @param viewModel ViewModel экрана
 * @param onBackClick Навигация назад (закрытие экрана; после успешного
 *   удаления — тот же колбэк, паритет деталей записи)
 * @param onEditClick Навигация к редактированию упражнения
 */
@Composable
fun ExerciseDetailScreen(
    viewModel: ExerciseDetailViewModel,
    onBackClick: () -> Unit,
    onEditClick: () -> Unit
) {
    val uiState by viewModel.uiState.collectAsState()
    val pendingDelete by viewModel.pendingDelete.collectAsState()
    val deleteError by viewModel.deleteError.collectAsState()

    ExerciseDetailScreenContent(
        state =
            ExerciseDetailScreenState(
                uiState = uiState,
                pendingDelete = pendingDelete,
                deleteError = deleteError,
                onBackClick = onBackClick,
                onEditClick = onEditClick,
                onDeleteClick = viewModel::requestDelete,
                onDeleteConfirm = { viewModel.confirmDelete(onDeleted = onBackClick) },
                onDeleteDismiss = viewModel::cancelDelete,
                onErrorShown = viewModel::onErrorShown
            )
    )
}

/**
 * Контент экрана просмотра упражнения: TopAppBar и состояние по центру.
 * UI-тесты и превью используют [ExerciseDetailScreenState] без ViewModel.
 */
@Composable
internal fun ExerciseDetailScreenContent(
    state: ExerciseDetailScreenState,
    modifier: Modifier = Modifier
) {
    val snackbarHostState = remember { SnackbarHostState() }
    ExerciseDetailErrorSnackbar(state = state, snackbarHostState = snackbarHostState)
    Scaffold(
        modifier = modifier,
        topBar = { ExerciseDetailTopAppBar(state = state) },
        snackbarHost = { SnackbarHost(snackbarHostState) }
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(paddingValues),
            contentAlignment = Alignment.Center
        ) {
            when (val uiState = state.uiState) {
                ExerciseDetailUiState.Loading -> Unit
                is ExerciseDetailUiState.Success -> ExerciseDetailContent(exercise = uiState.data)
                ExerciseDetailUiState.Error ->
                    Text(
                        text = stringResource(R.string.exercise_detail_not_found),
                        style = MaterialTheme.typography.bodyLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(horizontal = 24.dp)
                    )
            }
        }
        if (state.pendingDelete && state.uiState is ExerciseDetailUiState.Success) {
            ExerciseConfirmDialog(
                itemName = state.uiState.data.name,
                titleRes = R.string.exercise_delete_dialog_title,
                textRes = R.string.exercise_delete_dialog_text,
                confirmRes = R.string.exercise_delete_dialog_confirm,
                cancelRes = R.string.exercise_delete_dialog_cancel,
                confirmInError = true,
                onConfirm = state.onDeleteConfirm,
                onCancel = state.onDeleteDismiss
            )
        }
    }
}

/**
 * One-shot снекбар типизированной ошибки удаления (design D6): паттерн
 * `ExercisesErrorSnackbar` — показ и сброс [ExerciseDetailScreenState.onErrorShown]
 * после показа.
 */
@Composable
private fun ExerciseDetailErrorSnackbar(
    state: ExerciseDetailScreenState,
    snackbarHostState: SnackbarHostState
) {
    // Текст ошибки резолвится в композиции (stringResource), в эффект —
    // только показ; паттерн ExercisesErrorSnackbar.
    val errorMessage = state.deleteError?.let { deleteErrorText(it) }
    LaunchedEffect(state.deleteError) {
        val message = errorMessage ?: return@LaunchedEffect
        snackbarHostState.currentSnackbarData?.dismiss()
        snackbarHostState.showSnackbar(message)
        state.onErrorShown()
    }
}

/**
 * TopAppBar экрана просмотра: заголовок «Упражнение», стрелка назад;
 * actions «Изменить»/«Удалить» — только кастомному упражнению в `Success`
 * (design D5): стандартному доступна только архивация, в `Loading`/`Error`
 * действий над упражнением нет.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ExerciseDetailTopAppBar(
    state: ExerciseDetailScreenState,
    modifier: Modifier = Modifier
) {
    val showActions =
        state.uiState is ExerciseDetailUiState.Success && state.uiState.data.isCustom
    TopAppBar(
        title = { Text(stringResource(R.string.exercise_detail_title)) },
        modifier = modifier,
        navigationIcon = {
            IconButton(onClick = state.onBackClick) {
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = stringResource(R.string.back)
                )
            }
        },
        actions = {
            if (showActions) {
                IconButton(onClick = state.onEditClick) {
                    Icon(
                        imageVector = Icons.Filled.Edit,
                        contentDescription = stringResource(R.string.entry_list_menu_edit)
                    )
                }
                IconButton(onClick = state.onDeleteClick) {
                    Icon(
                        imageVector = Icons.Filled.Delete,
                        contentDescription = stringResource(R.string.entry_list_menu_delete)
                    )
                }
            }
        }
    )
}

/**
 * Детали упражнения по центру свободного места, без Card-фона —
 * утверждённый вариант «По центру» (design D2), паритет деталей записи:
 * иконка (`ExerciseIcon`, без tint), название `titleLarge` по центру,
 * категория `headlineMedium` `primary` через [categoryLabel], тип
 * измерения `bodyMedium` `onSurfaceVariant`, комментарий целиком в
 * тональном блоке `surfaceContainerHigh` (только при наличии).
 */
@Composable
private fun ExerciseDetailContent(
    exercise: Exercise,
    modifier: Modifier = Modifier
) {
    Column(
        modifier =
            modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        ExerciseIcon(iconNumber = exercise.iconNumber)
        Text(
            text = exercise.name,
            style = MaterialTheme.typography.titleLarge,
            textAlign = TextAlign.Center
        )
        Text(
            text = categoryLabel(exercise.category),
            style = MaterialTheme.typography.headlineMedium,
            color = MaterialTheme.colorScheme.primary
        )
        Text(
            text = measuredByText(exercise.measuredBy),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        val comment = exercise.comment
        if (!comment.isNullOrBlank()) {
            ExerciseDetailComment(comment = comment, modifier = Modifier.fillMaxWidth())
        }
    }
}

/** Локализованный тип измерения (`exercise_measured_by_*`). */
@Composable
private fun measuredByText(measuredBy: ExerciseMeasuredBy): String =
    stringResource(
        when (measuredBy) {
            ExerciseMeasuredBy.REPS -> R.string.exercise_measured_by_reps
            ExerciseMeasuredBy.TIME -> R.string.exercise_measured_by_time
        }
    )

/** Комментарий в тональном блоке — целиком (паритет деталей записи). */
@Composable
private fun ExerciseDetailComment(
    comment: String,
    modifier: Modifier = Modifier
) {
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.surfaceContainerHigh
    ) {
        Text(
            text = comment,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp)
        )
    }
}

// ---------- Превью (locale ru, Light/Dark пары) ----------

/** Фикстура превью: кастомное упражнение с иконкой и комментарием. */
private fun previewExercise(): Exercise =
    Exercise(
        id = 1,
        name = "Подтягивания",
        category = "PULL",
        isCustom = true,
        comment = "Хват сверху, без раскачки",
        createdAt = 0L,
        measuredBy = ExerciseMeasuredBy.REPS,
        iconNumber = ExerciseIcons.PULLUPS
    )

/** Фикстура превью: упражнение без комментария (слот не резервируется). */
private fun previewExerciseNoComment(): Exercise = previewExercise().copy(comment = null)

/** Фикстура превью: стандартное упражнение — без действий в навбаре (D5). */
private fun previewStandardExercise(): Exercise = previewExercise().copy(isCustom = false)

@Preview(name = "Success — Light", showBackground = true, locale = "ru")
@Composable
private fun ExerciseDetailSuccessLightPreview() {
    PreviewScaffold(appTheme = AppTheme.LIGHT) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Success(previewExercise()),
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

@Preview(name = "Success — Dark", showBackground = true, locale = "ru", uiMode = UI_MODE_NIGHT_YES)
@Composable
private fun ExerciseDetailSuccessDarkPreview() {
    PreviewScaffold(appTheme = AppTheme.DARK) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Success(previewExercise()),
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

@Preview(name = "Success без комментария — Light", showBackground = true, locale = "ru")
@Composable
private fun ExerciseDetailSuccessNoCommentLightPreview() {
    PreviewScaffold(appTheme = AppTheme.LIGHT) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Success(previewExerciseNoComment()),
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

@Preview(name = "Success без комментария — Dark", showBackground = true, locale = "ru", uiMode = UI_MODE_NIGHT_YES)
@Composable
private fun ExerciseDetailSuccessNoCommentDarkPreview() {
    PreviewScaffold(appTheme = AppTheme.DARK) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Success(previewExerciseNoComment()),
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

@Preview(name = "Стандартное без действий — Light", showBackground = true, locale = "ru")
@Composable
private fun ExerciseDetailStandardLightPreview() {
    PreviewScaffold(appTheme = AppTheme.LIGHT) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Success(previewStandardExercise()),
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

@Preview(name = "Стандартное без действий — Dark", showBackground = true, locale = "ru", uiMode = UI_MODE_NIGHT_YES)
@Composable
private fun ExerciseDetailStandardDarkPreview() {
    PreviewScaffold(appTheme = AppTheme.DARK) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Success(previewStandardExercise()),
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

@Preview(name = "Error — Light", showBackground = true, locale = "ru")
@Composable
private fun ExerciseDetailErrorLightPreview() {
    PreviewScaffold(appTheme = AppTheme.LIGHT) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Error,
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

@Preview(name = "Error — Dark", showBackground = true, locale = "ru", uiMode = UI_MODE_NIGHT_YES)
@Composable
private fun ExerciseDetailErrorDarkPreview() {
    PreviewScaffold(appTheme = AppTheme.DARK) {
        ExerciseDetailScreenContent(
            state =
                ExerciseDetailScreenState(
                    uiState = ExerciseDetailUiState.Error,
                    pendingDelete = false,
                    deleteError = null
                )
        )
    }
}

/** Обёртка превью: тема + фон (Scaffold контента рисует сам Surface). */
@Composable
private fun PreviewScaffold(
    appTheme: AppTheme,
    content: @Composable () -> Unit
) {
    JetpackMyWorkoutsTheme(appTheme = appTheme) {
        Surface(color = MaterialTheme.colorScheme.background) {
            Box(modifier = Modifier.fillMaxSize()) {
                content()
            }
        }
    }
}
