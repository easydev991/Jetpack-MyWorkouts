import SharedKit
import SwiftUI

// MARK: - Группировка записей по дням (паритет EntryDateGrouper.kt)

/// Секция списка записей главного экрана: календарная дата (полночь дня в
/// зоне `calendar`) и записи этого дня (паритет `DateSection`).
struct DateSection {
    /// Полночь календарного дня секции в зоне группировки.
    let date: Date

    /// Записи секции, по убыванию `date` (epoch millis).
    var items: [EntryListItem]
}

/// Группирует записи по календарному дню в зоне `calendar`
/// (паритет `groupEntriesByDate`, EntryDateGrouper.kt:29): вход сортируется
/// по дате убыванием до группировки — секции и записи строго по убыванию
/// независимо от порядка входа; пустых секций не бывает.
func groupEntriesByDate(
    _ entries: [EntryListItem],
    calendar: Calendar = .current
) -> [DateSection] {
    let sorted = entries.sorted { $0.date > $1.date }
    var sections: [DateSection] = []
    for item in sorted {
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: Double(item.date) / 1000))
        if var last = sections.popLast() {
            if calendar.isDate(last.date, inSameDayAs: day) {
                last.items.append(item)
                sections.append(last)
                continue
            }
            // День сменился — секция возвращается в список перед новой
            // (паритет Kotlin groupBy: секции не теряются)
            sections.append(last)
        }
        sections.append(DateSection(date: day, items: [item]))
    }
    return sections
}

// MARK: - Заголовки секций (паритет SectionDateFormatter.kt)

/// Правило выбора формата даты-заголовка секции (паритет
/// `sectionDateLabel`, SectionDateFormatter.kt:28): сегодня — без заголовка
/// (`nil`), «Вчера», короткий `EEE, d MMM` — для дат текущего года,
/// `EEE, dd.MM.yyyy` — для прошлых лет. Форматтеры и подпись «Вчера» —
/// параметры: чистая функция тестируется на фиксированной локали/зоне.
func sectionDateLabel(
    date: Date,
    today: Date,
    calendar: Calendar = .current,
    yesterdayLabel: String,
    currentYearFormatter: DateFormatter,
    archiveFormatter: DateFormatter
) -> String? {
    if calendar.isDate(date, inSameDayAs: today) {
        return nil
    }
    let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
    if calendar.isDate(date, inSameDayAs: yesterday) {
        return yesterdayLabel
    }
    if calendar.component(.year, from: date) == calendar.component(.year, from: today) {
        return currentYearFormatter.string(from: date)
    }
    return archiveFormatter.string(from: date)
}

// Форматтеры значений/длительности — Utilities/EntryValueFormatter.swift
// и Utilities/DurationFormatter.swift (паритет EntryValueFormatter.kt /
// DurationFormatter.kt).

// MARK: - Строка списка записей (паритет EntryListItemRow.kt)

/// Переиспользуемая строка списка записей главного экрана
/// (паритет `EntryListItemRow`): «иконка — название — значение» (текст
/// `FontWeight` medium), доп. вес при `weightKg > 0`, комментарий
/// (максимум 2 строки). Иконка упражнения рисуется векторно
/// `ExerciseIconView` (exercise-icon-display): известный номер — иконка
/// перед названием с отступом, `nil`/неизвестный — ничего не рисуется,
/// место не резервируется (тихий fallback паритета Android).
struct EntryRowView: View {
    let item: EntryListItem
    let separator: String

    /// Повторы или отформатированная длительность; «оба null» недостижимо
    /// при валидной записи — fallback «0» сохранён для тотальности ветки.
    private var valueText: String {
        let value =
            item.reps.map { "\($0.intValue)" }
                ?? DurationFormatter.formatDurationLocalized(Int32(item.durationSec?.intValue ?? 0))
        return EntryValueFormatter.formatEntryValue(sets: item.sets, value: value, separator: separator)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                // Отступ только при отрисованной иконке: при `nil` рендер
                // не выполняется и место под иконку не резервируется
                if let iconNumber = item.iconNumber {
                    ExerciseIconView(iconNumber: Int(iconNumber.intValue))
                        .padding(.trailing, 8)
                }
                Text(item.exerciseName)
                    .font(.body)
                    .fontWeight(.medium)
                Spacer(minLength: 12)
                Text(valueText)
                    .font(.body)
                    .fontWeight(.medium)
                    .multilineTextAlignment(.trailing)
            }
            if let weightKg = item.weightKg?.doubleValue, weightKg > 0 {
                HStack {
                    Text(String(localized: "entry_list_weight_label"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(String(format: String(localized: "entry_list_weight_value"), EntryValueFormatter.formatWeightKg(weightKg)))
                        .font(.subheadline)
                }
            }
            if let comment = item.comment, !comment.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Sticky-заголовок секции (паритет SectionHeader.kt): линия — подпись —
/// линия; фон не нужен — заголовок SwiftUI-списка непрозрачен сам.
struct SectionHeaderView: View {
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(Color.secondary)
                .frame(height: 1)
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            Rectangle()
                .fill(Color.secondary)
                .frame(height: 1)
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Главный экран

/// Главный экран — вкладка «Тренировки» (паритет MainScreen.kt): VM-обёртка
/// над `MainViewModel` (пакет 1, контракт секции 4) — подписка на
/// `uiState`, делегирование удаления. Review-запрос живёт не здесь, а в
/// ветке успеха сохранения записи (EntryCreateViewModel.save →
/// ReviewAutoRequestCoordinator): показ экрана его не инициирует. Вся
/// верстка — в `MainScreenContent`.
struct MainScreen: View {
    @State private var viewModel: MainViewModel
    let onAddEntryClick: () -> Void
    let onEditEntryClick: (Int64) -> Void
    let onOverviewClick: () -> Void
    let onOpenEntryClick: (Int64) -> Void

    /// Провайдер аналитики из environment (tap-события экрана, design D10):
    /// инъекция — `.environment(\.analyticsService)` в корне окна,
    /// Noop-дефолт накрывает превью и isolated-рендеры без инъекции.
    @Environment(\.analyticsService) private var analytics

    init(
        viewModel: MainViewModel,
        onAddEntryClick: @escaping () -> Void,
        onEditEntryClick: @escaping (Int64) -> Void = { _ in },
        onOverviewClick: @escaping () -> Void = {},
        onOpenEntryClick: @escaping (Int64) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onAddEntryClick = onAddEntryClick
        self.onEditEntryClick = onEditEntryClick
        self.onOverviewClick = onOverviewClick
        self.onOpenEntryClick = onOpenEntryClick
    }

    var body: some View {
        MainScreenContent(
            uiState: viewModel.uiState,
            onAddEntryClick: {
                // FAB-событие в точке нажатия (паритет design D10)
                analytics.log(
                    event: .UserAction(action: .OPEN_ENTRY_CREATE, value: nil)
                )
                onAddEntryClick()
            },
            onOverviewClick: {
                analytics.log(
                    event: .UserAction(action: .OPEN_OVERVIEW, value: nil)
                )
                onOverviewClick()
            },
            onEditEntryClick: onEditEntryClick,
            onRequestDelete: { viewModel.requestDelete(item: $0) },
            onConfirmDelete: { viewModel.confirmDelete() },
            onCancelDelete: { viewModel.cancelDelete() },
            onOpenDetails: { id in
                // Единый канал открытия деталей: лог события + навигация
                // (паритет MainScreen.openEntryDetails, design D9/D10)
                analytics.log(
                    event: .UserAction(action: .OPEN_ENTRY_DETAIL, value: nil)
                )
                onOpenEntryClick(id)
            }
        )
    }
}

/// Контент главного экрана (паритет `MainScreenContent`): заголовок
/// «Тренировки», кнопка обзора (пока есть записи), FAB создания записи,
/// список секций с long-press контекстным меню, алерт подтверждения
/// удаления, пустое состояние. Данные и колбэки — параметры: превью и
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
                    emptyState
                } else {
                    entryList(entries)
                }
            }
        }
        .navigationTitle(String(localized: "workouts_title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if hasEntries {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onOverviewClick()
                    } label: {
                        Image(systemName: "chart.pie.fill")
                            .accessibilityLabel(String(localized: "a11y_open_overview"))
                    }
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            fab
        }
        .alert(
            String(localized: "entry_list_delete_dialog_title"),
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
            Button(String(localized: "entry_list_menu_delete"), role: .destructive) {
                onConfirmDelete()
            }
            Button(String(localized: "cancel"), role: .cancel) {
                onCancelDelete()
            }
        } message: { item in
            Text(String(format: String(localized: "entry_list_delete_dialog_message"), item.exerciseName))
        }
    }

    /// Заглушка пустого состояния (паритет design Decision 6): один текст.
    private var emptyState: some View {
        Text(String(localized: "entry_list_empty"))
            .font(.body)
            .foregroundStyle(.secondary)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// FAB создания записи — общий FabButton (паритет FloatingActionButton).
    private var fab: some View {
        FabButton(
            action: onAddEntryClick,
            accessibilityLabel: String(localized: "add_workout")
        )
    }

    /// `List` секций (паритет `EntryListItems`): sticky-заголовки (кроме
    /// «Сегодня» — `sectionDateLabel` возвращает nil), строки с tap и
    /// long-press контекстным меню «Открыть/Изменить/Удалить».
    private func entryList(_ entries: [EntryListItem]) -> some View {
        let calendar = Calendar.current
        let sections = groupEntriesByDate(entries, calendar: calendar)
        let today = Date()
        let yesterdayLabel = String(localized: "entry_section_yesterday")
        let currentYearFormatter = DateFormatter.shortSectionDate
        let archiveFormatter = DateFormatter.archiveSectionDate
        let separator = String(localized: "entry_value_separator")

        return List {
            ForEach(sections, id: \.date) { section in
                Section {
                    ForEach(section.items, id: \.id) { item in
                        EntryRowView(item: item, separator: separator)
                            .onTapGesture {
                                // Тап по строке — открытие деталей (design D7)
                                onOpenDetails(item.id)
                            }
                            .contextMenu {
                                // Иконки — паритет Android DropdownMenuItem
                                // (глаз/карандаш/корзина) и меню каталога
                                Button {
                                    onOpenDetails(item.id)
                                } label: {
                                    Label(String(localized: "entry_list_menu_view"), systemImage: "eye")
                                }
                                Button {
                                    onEditEntryClick(item.id)
                                } label: {
                                    Label(String(localized: "entry_list_menu_edit"), systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    onRequestDelete(item)
                                } label: {
                                    Label(String(localized: "entry_list_menu_delete"), systemImage: "trash")
                                }
                            }
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets())
                    }
                } header: {
                    if let label = sectionDateLabel(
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

// MARK: - Форматтеры заголовков секций (общие экземпляры)

/// Не private: форматтеры переиспользуются заголовками секций/дат на других
/// экранах (DrillEntriesList статистики, строки рекордов) — создание
/// DateFormatter на рендер дорого.
extension DateFormatter {
    /// Формат дат текущего года — паритет `DateTimeFormatter.ofPattern("EEE, d MMM")`
    /// с локалью по умолчанию (без ветвления ru/en).
    static let shortSectionDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, d MMM"
        return formatter
    }()

    /// Формат дат прошлых лет — паритет `DateTimeFormatter.ofPattern("EEE, dd.MM.yyyy")`.
    static let archiveSectionDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, dd.MM.yyyy"
        return formatter
    }()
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
            Int64(calendar.date(bySettingHour: hour, minute: 30, second: 0, of: day)!
                .timeIntervalSince1970 * 1000)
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
