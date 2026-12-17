import SharedKit
import SwiftUI

// MARK: - Экран выбора упражнения (VM-обёртка, паритет ExercisePickerScreen.kt)

/// Экран выбора упражнения для формы записи (exercise-picker-screen):
/// VM-обёртка над `ExercisePickerViewModel` (design D2) — подписка на
/// состояние и колбэки; вся верстка — в `ExercisePickerScreenContent`.
/// Системная back-кнопка и свайп — стандарт (design D6).
struct ExercisePickerScreen: View {
    @State private var viewModel: ExercisePickerViewModel
    let onPick: (Int64) -> Void
    let onCreateClick: () -> Void

    init(
        viewModel: ExercisePickerViewModel,
        onPick: @escaping (Int64) -> Void,
        onCreateClick: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onPick = onPick
        self.onCreateClick = onCreateClick
    }

    var body: some View {
        ExercisePickerScreenContent(
            query: Binding(
                get: { viewModel.query },
                set: { viewModel.onQueryChange(text: $0) }
            ),
            exercises: viewModel.exercises,
            isLoaded: viewModel.isLoaded,
            selectedExerciseId: viewModel.selectedExerciseId,
            onPick: onPick,
            onCreateClick: onCreateClick
        )
    }
}

// MARK: - Контент экрана (паритет ExerciseCatalogList + ExercisePickerRow)

/// Контент экрана выбора: `List` — секция строк «иконка + название +
/// галочка» и после неё отдельная секция «Создать упражнение» (design D6).
/// Секция строк — только при непустом результате: при пустом поиске блок
/// кнопки остаётся верхним (спека «iOS — системный пустой вид поиска»),
/// поверх списка — системный `ContentUnavailableView.search` оверлеем.
/// Поиск — системное поле в навбаре (D6); поле и его очистка системные,
/// лупы нет (design D9). До первой эмиссии Room (`isLoaded = false`)
/// контент не рисуется — пустой каталог в начальном состоянии ещё не
/// «пустой результат» (паритет Android ExerciseCatalogList).
/// Данные и колбэки — параметры: превью передают готовое состояние без
/// ViewModel (паритет `ExerciseCreateScreenState`).
struct ExercisePickerScreenContent: View {
    /// Поисковый запрос — `Binding` поверх VM (`searchable` требует
    /// двустороннюю связь; источник истины — VM, design D2).
    let query: Binding<String>
    let exercises: [Exercise]
    let isLoaded: Bool
    /// id упражнения, выбранного на форме записи — галочка строки (design D4).
    let selectedExerciseId: Int64?
    let onPick: (Int64) -> Void
    let onCreateClick: () -> Void

    var body: some View {
        List {
            if isLoaded {
                if !exercises.isEmpty {
                    Section {
                        ForEach(exercises, id: \.id) { exercise in
                            row(exercise)
                        }
                    }
                }
                Section {
                    Button(action: onCreateClick) {
                        Label(String(localized: .createExercise), systemImage: "plus")
                    }
                }
            }
        }
        .searchable(
            text: query,
            placement: .navigationBarDrawer(displayMode: .automatic)
        )
        .navigationTitle(String(localized: .entryFieldExercise))
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isLoaded, exercises.isEmpty {
                ContentUnavailableView.search
            }
        }
    }

    /// Строка упражнения (паритет Android ExercisePickerRow): иконка по
    /// правилам `ExerciseIconView` (exercise-icon-display: `nil`/неизвестный
    /// номер — ничего не рисуется, место не резервируется, без описания —
    /// design D10), название, галочка текущего выбора. Озвучивается
    /// названием; для текущего выбора — value «Выбрано» (design D10,
    /// паритет contentDescription галочки Android).
    private func row(_ exercise: Exercise) -> some View {
        Button {
            onPick(exercise.id)
        } label: {
            HStack(spacing: 12) {
                ExerciseIconView(iconNumber: exercise.iconNumber.map { Int($0.intValue) })
                Text(exercise.name)
                Spacer(minLength: 12)
                if exercise.id == selectedExerciseId {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(
            exercise.id == selectedExerciseId
                ? String(localized: .exerciseSelected)
                : ""
        )
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

private extension ExercisePickerScreenContent {
    /// Фикстура каталога: стандартные + кастомное (паритет
    /// ExercisesScreenContent.previewExercises).
    static func previewExercises() -> [Exercise] {
        func exercise(_ id: Int32, _ name: String, _ category: String, isCustom: Bool = false) -> Exercise {
            Exercise(
                id: Int64(id),
                name: name,
                category: category,
                isCustom: isCustom,
                comment: isCustom ? "Лёгкий вариант" : nil,
                createdAt: 0,
                measuredBy: id == 2 ? ExerciseMeasuredBy.time : ExerciseMeasuredBy.reps,
                isArchived: false,
                iconNumber: KotlinInt(int: id)
            )
        }
        return [
            exercise(13, "Подтягивания", "PULL"),
            exercise(2, "Планка", "CORE"),
            exercise(1, "Разводка гантелей", "PUSH", isCustom: true)
        ]
    }

    /// Короткий результат поиска («Под» — одна строка).
    static func previewSearchResults() -> [Exercise] {
        [previewExercises()[0]]
    }
}

#Preview("Список") {
    NavigationStack {
        ExercisePickerScreenContent(
            query: .constant(""),
            exercises: ExercisePickerScreenContent.previewExercises(),
            isLoaded: true,
            selectedExerciseId: 13,
            onPick: { _ in },
            onCreateClick: {}
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Список — тёмная") {
    NavigationStack {
        ExercisePickerScreenContent(
            query: .constant(""),
            exercises: ExercisePickerScreenContent.previewExercises(),
            isLoaded: true,
            selectedExerciseId: 13,
            onPick: { _ in },
            onCreateClick: {}
        )
    }
    .preferredColorScheme(.dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Поиск с результатами") {
    NavigationStack {
        ExercisePickerScreenContent(
            query: .constant("Под"),
            exercises: ExercisePickerScreenContent.previewSearchResults(),
            isLoaded: true,
            selectedExerciseId: nil,
            onPick: { _ in },
            onCreateClick: {}
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Пустой поиск") {
    NavigationStack {
        ExercisePickerScreenContent(
            query: .constant("Юу"),
            exercises: [],
            isLoaded: true,
            selectedExerciseId: nil,
            onPick: { _ in },
            onCreateClick: {}
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
