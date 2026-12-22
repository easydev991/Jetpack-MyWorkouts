import SharedKit
import SwiftUI

/// Контент главного экрана (паритет `MainScreenContent`): заголовок
/// «Тренировки», кнопка обзора (пока есть записи), FAB создания записи,
/// список секций со свайп-действиями строки («Изменить», «Удалить»),
/// алерт подтверждения удаления, пустое состояние. Данные и колбэки — параметры: превью и
/// тесты передают готовое состояние без ViewModel (паритет
/// `MainScreenState` Android).
struct MainScreenContent: View {
    let uiState: MainUiState
    var onAddEntryClick: () -> Void = {}
    var onOverviewClick: () -> Void = {}
    var onEditEntryClick: (Int64) -> Void = { _ in }
    var onRequestDelete: (EntryListItem) -> Void = { _ in }
    var onConfirmDelete: () -> Void = {}
    var onCancelDelete: () -> Void = {}
    var onOpenDetails: (Int64) -> Void = { _ in }

    /// Запись с открытым алертом удаления (паритет pendingItem lookup).
    private var pendingItem: EntryListItem? {
        if case let .success(entries, pendingDeleteId) = uiState, let pendingDeleteId {
            return entries.first { $0.id == pendingDeleteId }
        }
        return nil
    }

    /// Кнопка обзора видима, пока есть записи (спека: исчезает при
    /// удалении последней записи).
    private var hasEntries: Bool {
        if case let .success(entries, _) = uiState {
            return !entries.isEmpty
        }
        return false
    }

    var body: some View {
        ZStack {
            switch uiState {
            case .loading:
                Color.clear
            case let .success(entries, _):
                if entries.isEmpty {
                    emptyStateView
                } else {
                    makeEntryListView(entries: entries)
                }
            }
        }
        .navigationTitle(String(localized: .workoutsTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if hasEntries {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onOverviewClick()
                    } label: {
                        Image(systemName: "chart.pie.fill")
                            .accessibilityLabel(String(localized: .a11YOpenOverview))
                    }
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            fabView
        }
        .alert(
            String(localized: .entryListDeleteDialogTitle),
            isPresented: Binding(
                get: { pendingItem != nil },
                set: {
                    if !$0 {
                        onCancelDelete()
                    }
                }
            ),
            presenting: pendingItem
        ) { _ in
            Button(String(localized: .entryListMenuDelete), role: .destructive) {
                onConfirmDelete()
            }
            Button(String(localized: .cancel), role: .cancel) {
                onCancelDelete()
            }
        } message: { item in
            Text(String(localized: .entryListDeleteDialogMessage(item.exerciseName)))
        }
    }
}

// MARK: - Фрагменты верстки

private extension MainScreenContent {
    /// Заглушка пустого состояния (паритет design Decision 6): один текст.
    var emptyStateView: some View {
        Text(String(localized: .entryListEmpty))
            .font(.body)
            .foregroundStyle(.secondary)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// FAB создания записи — общий FabButton (паритет FloatingActionButton).
    var fabView: some View {
        FabButton(
            action: onAddEntryClick,
            accessibilityLabel: String(localized: .addWorkout)
        )
    }

    /// `List` секций (паритет `EntryListItems`): sticky-заголовки (кроме
    /// «Сегодня» — `sectionDateLabel` возвращает nil), строки с tap-открытием
    /// деталей и trailing-свайпом «Удалить»/«Изменить» (design D2).
    func makeEntryListView(entries: [EntryListItem]) -> some View {
        let calendar = Calendar.current
        let sections = EntryListFormatting.groupEntriesByDate(entries, calendar: calendar)
        let today = Date()
        let yesterdayLabel = String(localized: .entrySectionYesterday)
        let currentYearFormatter = DateFormatter.shortSectionDate
        let archiveFormatter = DateFormatter.archiveSectionDate
        let separator = String(localized: .entryValueSeparator)

        return List {
            ForEach(sections, id: \.date) { section in
                Section {
                    ForEach(section.items, id: \.id) { item in
                        EntryRowView(item: item, separator: separator)
                            .onTapGesture {
                                // Тап по строке — открытие деталей (design D7)
                                onOpenDetails(item.id)
                            }
                            // Свайп trailing: порядок и роли — образец
                            // SwiftUI-Days MainScreen+ListView; полный свайп
                            // действие не выполняет, leading не используется
                            // (design D2).
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                SwipeDeleteButton(title: String(localized: .entryListMenuDelete)) {
                                    onRequestDelete(item)
                                }
                                SwipeEditButton(title: String(localized: .entryListMenuEdit)) {
                                    onEditEntryClick(item.id)
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets())
                    }
                } header: {
                    if let label = EntryListFormatting.sectionDateLabel(
                        date: section.date,
                        today: today,
                        calendar: calendar,
                        yesterdayLabel: yesterdayLabel,
                        currentYearFormatter: currentYearFormatter,
                        archiveFormatter: archiveFormatter
                    ) {
                        SectionHeaderView(title: label)
                            // Граничный сепаратор секции рисуется на
                            // строке-хедере; Android-паритет без линий.
                                .listRowSeparator(.hidden)
                    }
                }
            }
        }
        .listStyle(.plain)
        // Межсекционный зазор List не входит в Android-паритет
        // (LazyColumn: весь зазор — паддинги строки и хедера).
        .listSectionSpacing(0)
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

private extension MainScreenContent {
    /// Фикстура записей за два дня: сегодня (без заголовка) и прошлый год
    /// (архивный формат заголовка).
    static func previewEntries() -> [EntryListItem] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        func millis(_ day: Date, hour: Int) -> Int64 {
            Int64(
                calendar.date(bySettingHour: hour, minute: 30, second: 0, of: day)!
                    .timeIntervalSince1970 * 1000
            )
        }
        let previousYear = calendar.date(byAdding: .year, value: -1, to: today)!
        return [
            EntryListItem(
                id: 2, exerciseName: "Отжимания от пола", iconNumber: KotlinInt(int: 15),
                sets: 4, reps: KotlinInt(int: 12), durationSec: nil,
                weightKg: KotlinDouble(double: 5.0), comment: "Широкий хват",
                date: millis(today, hour: 9)
            ),
            EntryListItem(
                id: 1, exerciseName: "Планка", iconNumber: nil,
                sets: 3, reps: nil, durationSec: KotlinInt(int: 150), weightKg: nil,
                comment: nil, date: millis(previousYear, hour: 20)
            )
        ]
    }

    static func makePreview(uiState: MainUiState) -> MainScreenContent {
        MainScreenContent(uiState: uiState)
    }
}

#Preview("Главный экран — список") {
    MainScreenContent.makePreview(
        uiState: .success(entries: MainScreenContent.previewEntries(), pendingDeleteId: nil)
    )
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Главный экран — пустое состояние") {
    MainScreenContent.makePreview(uiState: .success(entries: [], pendingDeleteId: nil))
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
