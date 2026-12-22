import SharedKit
import SwiftUI

/// Контент экрана деталей записи (паритет `EntryDetailScreenContent`):
/// заголовок «Детали записи», стрелка назад; actions «Изменить»/«Удалить»
/// только в `Success`; контент по центру без Card-фона — иконка,
/// название, крупное значение «4 х 10 (+ 5 кг)», дата/время, комментарий
/// в тональном блоке.
struct EntryDetailScreenContent: View {
    let uiState: EntryDetailUiState
    var pendingDelete = false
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
                Text(String(localized: .entryDetailNotFound))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(String(localized: .entryDetailTitle))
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
        .alert(
            String(localized: .entryListDeleteDialogTitle),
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
            Button(String(localized: .entryListMenuDelete), role: .destructive) {
                onDeleteConfirm()
            }
            Button(String(localized: .cancel), role: .cancel) {
                onDeleteDismiss()
            }
        } message: { item in
            Text(String(localized: .entryListDeleteDialogMessage(item.exerciseName)))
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

#if DEBUG

// MARK: - Превью (locale ru)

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

#Preview("Детали записи — Success") {
    NavigationStack {
        EntryDetailScreenContent(uiState: .success(data: EntryDetailScreenContent.previewItem()))
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Детали записи — запись не найдена") {
    NavigationStack {
        EntryDetailScreenContent(uiState: .error)
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
