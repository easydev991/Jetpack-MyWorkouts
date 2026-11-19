import SharedKit
import SwiftUI

/// Экран деталей записи (паритет EntryDetailScreen.kt): только просмотр,
/// без редактирования на самом экране. VM-обёртка над `EntryDetailViewModel`
/// (паритет Kotlin-VM: uiState Loading/Success/Error, pendingDelete,
/// трёхшаговое удаление с навигацией назад после успеха); вся верстка —
/// в `EntryDetailScreenContent`.
struct EntryDetailScreen: View {
    @State private var viewModel: EntryDetailViewModel
    let onBackClick: () -> Void
    let onEditClick: () -> Void

    init(
        viewModel: EntryDetailViewModel,
        onBackClick: @escaping () -> Void,
        onEditClick: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
        self.onEditClick = onEditClick
    }

    var body: some View {
        EntryDetailScreenContent(
            uiState: viewModel.uiState,
            pendingDelete: viewModel.pendingDelete,
            onDeleteClick: { viewModel.requestDelete() },
            onDeleteConfirm: { viewModel.confirmDelete(onDeleted: onBackClick) },
            onDeleteDismiss: { viewModel.cancelDelete() },
            onEditClick: onEditClick,
            onBackClick: onBackClick
        )
    }
}

/// Контент экрана деталей записи (паритет `EntryDetailScreenContent`):
/// заголовок «Детали записи», стрелка назад; actions «Изменить»/«Удалить»
/// только в `Success`; контент по центру без Card-фона — иконка,
/// название, крупное значение «4 х 10 (+ 5 кг)», дата/время, комментарий
/// в тональном блоке.
struct EntryDetailScreenContent: View {
    let uiState: EntryDetailUiState
    var pendingDelete: Bool = false
    var onDeleteClick: () -> Void = {}
    var onDeleteConfirm: () -> Void = {}
    var onDeleteDismiss: () -> Void = {}
    var onEditClick: () -> Void = {}
    var onBackClick: () -> Void = {}

    /// Actions «Изменить»/«Удалить» — только в `Success` (design Decision 6).
    private var showActions: Bool {
        if case .success = uiState {
            return true
        }
        return false
    }

    var body: some View {
        ZStack {
            switch uiState {
            case .loading:
                Color.clear
            case let .success(item):
                EntryDetailContentView(item: item)
            case .error:
                Text(String(localized: "entry_detail_not_found"))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(String(localized: "entry_detail_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showActions {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onEditClick) {
                        Image(systemName: "pencil")
                            .accessibilityLabel(String(localized: "entry_list_menu_edit"))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onDeleteClick) {
                        Image(systemName: "trash")
                            .accessibilityLabel(String(localized: "entry_list_menu_delete"))
                    }
                }
            }
        }
        .alert(
            String(localized: "entry_list_delete_dialog_title"),
            isPresented: Binding(
                get: { pendingDelete && showActions },
                set: {
                    if !$0 {
                        onDeleteDismiss()
                    }
                }
            ),
            presenting: successItem
        ) { _ in
            Button(String(localized: "entry_list_menu_delete"), role: .destructive) {
                onDeleteConfirm()
            }
            Button(String(localized: "cancel"), role: .cancel) {
                onDeleteDismiss()
            }
        } message: { item in
            Text(String(format: String(localized: "entry_list_delete_dialog_message"), item.exerciseName))
        }
    }

    /// Запись для алерта удаления (паритет `state.uiState.data`).
    private var successItem: EntryListItem? {
        if case let .success(item) = uiState {
            return item
        }
        return nil
    }
}

/// Детали записи по центру свободного места (паритет `EntryDetailContent`,
/// утверждённый вариант A2): ширина не ограничена, горизонтальный отступ 24.
struct EntryDetailContentView: View {
    let item: EntryListItem

    /// Значение деталей (паритет `entryDetailsValueText`): повторы или
    /// длительность + опциональный локализованный суффикс веса.
    private var valueText: String {
        let value = item.reps.map { "\($0.intValue)" }
            ?? DurationFormatter.formatDurationLocalized(Int32(item.durationSec?.intValue ?? 0))
        let weightSuffix: String? = item.weightKg.flatMap { weight in
            let weightKg = weight.doubleValue
            guard weightKg > 0 else { return nil }
            return String(format: String(localized: "entry_details_weight_suffix"), EntryValueFormatter.formatWeightKg(weightKg))
        }
        return EntryValueFormatter.formatEntryDetailsValue(
            sets: item.sets,
            value: value,
            separator: String(localized: "entry_value_separator"),
            weightSuffix: weightSuffix
        )
    }

    var body: some View {
        VStack(spacing: 8) {
            // Иконка упражнения по номеру (паритет EntryDetailScreen.kt):
            // известный номер — векторная иконка над названием,
            // `nil`/неизвестный — ничего не рисуется, место не резервируется.
            ExerciseIconView(iconNumber: item.iconNumber.map { Int($0.intValue) })
            Text(item.exerciseName)
                .font(.title2)
                .multilineTextAlignment(.center)
            Text(valueText)
                .font(.title)
                .fontWeight(.semibold)
                .foregroundStyle(Color.accentColor)
            Text(EntryValueFormatter.formatDetailDateTime(item.date))
                .font(.caption)
                .foregroundStyle(.secondary)
            if let comment = item.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.secondary.opacity(0.15))
                    )
            }
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

private extension EntryDetailScreenContent {
    /// Фикстура деталей: REPS с иконкой, весом и комментарием.
    static func previewItem() -> EntryListItem {
        EntryListItem(
            id: 1,
            exerciseName: "Отжимания от пола",
            iconNumber: KotlinInt(int: 15),
            sets: 4,
            reps: KotlinInt(int: 10),
            durationSec: nil,
            weightKg: KotlinDouble(double: 5.0),
            comment: "Техника: спина прямая",
            date: Int64(Date().timeIntervalSince1970 * 1000)
        )
    }
}

#Preview("Детали записи — Success (светлая)") {
    NavigationStack {
        EntryDetailScreenContent(uiState: .success(data: EntryDetailScreenContent.previewItem()))
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Детали записи — Success (тёмная)") {
    NavigationStack {
        EntryDetailScreenContent(uiState: .success(data: EntryDetailScreenContent.previewItem()))
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Детали записи — запись не найдена (светлая)") {
    NavigationStack {
        EntryDetailScreenContent(uiState: .error)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Детали записи — запись не найдена (тёмная)") {
    NavigationStack {
        EntryDetailScreenContent(uiState: .error)
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
