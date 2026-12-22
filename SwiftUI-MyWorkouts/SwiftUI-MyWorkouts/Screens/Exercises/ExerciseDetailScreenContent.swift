import SharedKit
import SwiftUI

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
