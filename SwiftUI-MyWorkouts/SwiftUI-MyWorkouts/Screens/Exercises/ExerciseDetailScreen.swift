import SharedKit
import SwiftUI

// MARK: - Экран деталей упражнения (VM-обёртка, паритет ExerciseDetailScreen.kt)

/// Экран деталей упражнения: только просмотр, VM-обёртка над
/// `ExerciseDetailViewModel` (контракт VM — пакет 1, tasks.md 3.1–3.2:
/// uiState Loading/Success/Error, трёхшаговое удаление с пре-чеком,
/// one-shot снекбар ошибок). Вся верстка — в `ExerciseDetailScreenContent`.
struct ExerciseDetailScreen: View {
    @State private var viewModel: ExerciseDetailViewModel
    let onBackClick: () -> Void
    let onEditClick: () -> Void

    /// Текст one-shot снекбара; `nil` — скрыт (паритет SnackbarHostState).
    @State private var snackbarText: String?

    /// Длительность показа снекбара (паритет ExercisesScreen: ≈3 с).
    private static let snackbarDurationMs: UInt64 = 3000

    init(
        viewModel: ExerciseDetailViewModel,
        onBackClick: @escaping () -> Void,
        onEditClick: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
        self.onEditClick = onEditClick
    }

    var body: some View {
        ExerciseDetailScreenContent(
            uiState: viewModel.uiState,
            pendingDelete: viewModel.pendingDelete,
            onDeleteClick: { viewModel.requestDelete() },
            onDeleteConfirm: { viewModel.confirmDelete(onDeleted: onBackClick) },
            onDeleteDismiss: { viewModel.cancelDelete() },
            onEditClick: onEditClick
        )
        // Снекбар one-shot: приход ошибки (смена Equatable-проекции) —
        // показ текста и немедленный сброс канала VM (паритет
        // ExercisesScreen.onErrorShown после showSnackbar).
        .onChange(of: errorTrigger) { _, new in
                guard let message = snackbarMessage(for: new) else { return }
                snackbarText = message
                viewModel.onErrorShown()
            }
            .task(id: snackbarText) {
                guard snackbarText != nil else { return }
                try? await Task.sleep(nanoseconds: Self.snackbarDurationMs * 1_000_000)
                if !Task.isCancelled {
                    snackbarText = nil
                }
            }
            .overlay(alignment: .bottom) { snackbar }
    }

    // MARK: Снекбар ошибок удаления (паритет ExercisesErrorSnackbar)

    /// Equatable-проекция one-shot ошибки UiState: SharedKit-классы ошибок
    /// не Equatable, поэтому для `.onChange` ошибка сворачивается в enum-вид.
    private struct ErrorTrigger: Equatable {
        var delete: DeleteErrorKind?
    }

    private var errorTrigger: ErrorTrigger {
        ErrorTrigger(delete: DeleteErrorMessages.kind(for: viewModel.deleteError))
    }

    /// Локализованный текст ошибки для снекбара (паритет deleteErrorText).
    private func snackbarMessage(for trigger: ErrorTrigger) -> String? {
        trigger.delete.map(DeleteErrorMessages.message(for:))
    }

    /// Плашка снекбара: инверсная подложка (паритет тёмного Snackbar M3).
    @ViewBuilder
    private var snackbar: some View {
        if let snackbarText {
            Text(snackbarText)
                .font(.subheadline)
                .foregroundStyle(Color(.systemBackground))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.9), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
        }
    }
}

// MARK: - Контент экрана (паритет ExerciseDetailScreenContent + ScreenState)

/// Контент экрана деталей упражнения: заголовок по ключу
/// `exerciseDetailTitle` («Упражнение», design D3), системная
/// back-кнопка; Edit/Delete — только в `Success` и только
/// кастомному упражнению (design D5). Контент «По центру» (design D2).
/// Данные и колбэки — параметры: превью передают готовое состояние без
/// ViewModel (паритет `ExerciseDetailScreenState`).
struct ExerciseDetailScreenContent: View {
    let uiState: ExerciseDetailUiState
    var pendingDelete = false
    var onDeleteClick: () -> Void = {}
    var onDeleteConfirm: () -> Void = {}
    var onDeleteDismiss: () -> Void = {}
    var onEditClick: () -> Void = {}

    /// Действия в toolbar — только в `Success` и только кастомному
    /// упражнению (design D5: стандартное — просмотр без кнопок).
    private var showActions: Bool {
        if case let .success(exercise) = uiState {
            return exercise.isCustom
        }
        return false
    }

    /// Упражнение для диалога подтверждения удаления (`nil` — нет Success).
    private var successExercise: Exercise? {
        if case let .success(exercise) = uiState {
            return exercise
        }
        return nil
    }

    var body: some View {
        ZStack {
            switch uiState {
            case .loading:
                Color.clear
            case let .success(exercise):
                ExerciseDetailContentView(exercise: exercise)
            case .error:
                Text(String(localized: .exerciseDetailNotFound))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(String(localized: .exerciseDetailTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showActions {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onEditClick()
                    } label: {
                        Image(systemName: "pencil")
                            .accessibilityLabel(String(localized: .entryListMenuEdit))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onDeleteClick()
                    } label: {
                        Image(systemName: "trash")
                            .accessibilityLabel(String(localized: .entryListMenuDelete))
                    }
                }
            }
        }
        // Диалог подтверждения удаления — реюз ключей `exerciseDeleteDialog*`
        // (тот же набор, что у алерта удаления в списке каталога).
        .confirmationDialog(
            String(localized: .exerciseDeleteDialogTitle),
            isPresented: Binding(
                get: { pendingDelete && showActions },
                set: {
                    if !$0 {
                        onDeleteDismiss()
                    }
                }
            ),
            titleVisibility: .visible,
            presenting: successExercise
        ) { _ in
            Button(String(localized: .exerciseDeleteDialogConfirm), role: .destructive) {
                onDeleteConfirm()
            }
            Button(String(localized: .exerciseDeleteDialogCancel), role: .cancel) {
                onDeleteDismiss()
            }
        } message: { exercise in
            Text(String(localized: .exerciseDeleteDialogText(exercise.name)))
        }
    }
}

/// Детали упражнения «По центру» (design D2, паритет `ExerciseDetailContent`):
/// иконка без tint, название, категория крупным primary-цветом, тип
/// измерения мелким secondary, комментарий целиком в тональном блоке
/// (только при наличии — пустой комментарий слот не резервирует).
struct ExerciseDetailContentView: View {
    let exercise: Exercise

    /// Локализованный тип измерения (`exercise_measured_by_*`).
    /// Kotlin-enum бриджится как класс (SharedKitKotlinEnum) — switch
    /// недопустим, сравнение по identity (прецедент ExerciseCreateScreen).
    private var measuredByText: String {
        exercise.measuredBy === ExerciseMeasuredBy.time
            ? String(localized: .exerciseMeasuredByTime)
            : String(localized: .exerciseMeasuredByReps)
    }

    var body: some View {
        VStack(spacing: 8) {
            ExerciseIconView(iconNumber: exercise.iconNumber.map { Int($0.intValue) })
            Text(exercise.name)
                .font(.title2)
                .multilineTextAlignment(.center)
            Text(CategoryLabels.categoryLabel(exercise.category))
                .font(.title)
                .foregroundStyle(Color.accentColor)
            Text(measuredByText)
                .foregroundStyle(.secondary)
            if let comment = exercise.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                // Комментарий в тональном блоке (паритет surfaceContainerHigh,
                // скругление 12dp), текст целиком
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.secondary.opacity(0.15))
                    )
            }
        }
        .padding(.horizontal, 24)
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

private extension ExerciseDetailScreenContent {
    /// Фикстура превью: кастомное упражнение с иконкой и комментарием.
    static func previewExercise() -> Exercise {
        Exercise(
            id: 1,
            name: "Подтягивания",
            category: "PULL",
            isCustom: true,
            comment: "Хват сверху, без раскачки",
            createdAt: 0,
            measuredBy: ExerciseMeasuredBy.reps,
            isArchived: false,
            iconNumber: KotlinInt(int: 13)
        )
    }

    /// Фикстура: без комментария (слот не резервируется).
    static func previewExerciseNoComment() -> Exercise {
        Exercise(
            id: 1,
            name: "Подтягивания",
            category: "PULL",
            isCustom: true,
            comment: nil,
            createdAt: 0,
            measuredBy: ExerciseMeasuredBy.reps,
            isArchived: false,
            iconNumber: KotlinInt(int: 13)
        )
    }

    /// Фикстура: стандартное упражнение — без действий в toolbar (design D5).
    static func previewStandardExercise() -> Exercise {
        Exercise(
            id: 2,
            name: "Отжимания от пола",
            category: "PUSH",
            isCustom: false,
            comment: nil,
            createdAt: 0,
            measuredBy: ExerciseMeasuredBy.reps,
            isArchived: false,
            iconNumber: KotlinInt(int: 15)
        )
    }
}

#Preview("Детали упражнения — кастомное с комментарием") {
    NavigationStack {
        ExerciseDetailScreenContent(uiState: .success(data: ExerciseDetailScreenContent.previewExercise()))
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Детали упражнения — без комментария") {
    NavigationStack {
        ExerciseDetailScreenContent(uiState: .success(data: ExerciseDetailScreenContent.previewExerciseNoComment()))
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Детали упражнения — стандартное (без действий)") {
    NavigationStack {
        ExerciseDetailScreenContent(uiState: .success(data: ExerciseDetailScreenContent.previewStandardExercise()))
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Детали упражнения — не найдено") {
    NavigationStack {
        ExerciseDetailScreenContent(uiState: .error)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
