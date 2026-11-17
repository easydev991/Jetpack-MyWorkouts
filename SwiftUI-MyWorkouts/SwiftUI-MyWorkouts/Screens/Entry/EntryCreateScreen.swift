import SharedKit
import SwiftUI

/// Экран записи о выполнении (паритет EntryCreateScreen.kt): создание
/// (FAB, `entryId == -1`) и редактирование (`entryId != -1`) — VM-обёртка
/// над `EntryCreateViewModel` (пакет 1, контракт секции 4); вся верстка —
/// в `EntryCreateScreenContent`.
struct EntryCreateScreen: View {
    @State private var viewModel: EntryCreateViewModel
    let onBackClick: () -> Void
    let onOpenSettings: () -> Void

    init(
        viewModel: EntryCreateViewModel,
        onBackClick: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onBackClick = onBackClick
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        EntryCreateScreenContent(
            uiState: viewModel.uiState,
            onExerciseChange: { viewModel.onExerciseChange(exercise: $0) },
            onSetsChange: { viewModel.onSetsChange(text: $0) },
            onRepsChange: { viewModel.onRepsChange(text: $0) },
            onDurationChange: { viewModel.onDurationChange(durationSec: $0) },
            onWeightChange: { viewModel.onWeightChange(text: $0) },
            onDateChange: { viewModel.onDateChange(date: $0) },
            onTimeChange: { viewModel.onTimeChange(hour: $0, minute: $1) },
            onCommentChange: { viewModel.onCommentChange(text: $0) },
            onSaveClick: { viewModel.save(onSaved: onBackClick) },
            onOpenSettings: onOpenSettings,
            onBackClick: onBackClick
        )
    }
}

/// Контент экрана создания записи (паритет `EntryCreateScreenContent`):
/// выбор упражнения, подходы, типозависимое поле (повторы или
/// длительность), дата и время, комментарий; кнопка сохранения закреплена
/// снизу, подсказки `entry_hint_*` и ошибка сохранения — под кнопкой.
/// Алерт подтверждения закрытия при несохранённых изменениях.
struct EntryCreateScreenContent: View {
    let uiState: EntryCreateUiState
    var onExerciseChange: (Exercise) -> Void = { _ in }
    var onSetsChange: (String) -> Void = { _ in }
    var onRepsChange: (String) -> Void = { _ in }
    var onDurationChange: (Int32?) -> Void = { _ in }
    var onWeightChange: (String) -> Void = { _ in }
    var onDateChange: (Date) -> Void = { _ in }
    var onTimeChange: (Int32, Int32) -> Void = { _, _ in }
    var onCommentChange: (String) -> Void = { _ in }
    var onSaveClick: () -> Void = {}
    var onOpenSettings: () -> Void = {}
    var onBackClick: () -> Void = {}

    @State private var showConfirmDialog = false

    private var calendar: Calendar {
        .current
    }

    /// День открытия экрана (паритет openMomentMillis-границы): даты позже
    /// дня открытия в пикере невыделяемы.
    private var endOfOpenDay: Date {
        let openMoment = Date(timeIntervalSince1970: Double(uiState.openMomentMillis) / 1000)
        let startOfDay = calendar.startOfDay(for: openMoment)
        return calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? openMoment
    }

    var body: some View {
        form
            .navigationTitle(
                uiState.isEditMode
                    ? String(localized: "entry_edit_title")
                    : String(localized: "entry_create_title")
            )
            .navigationBarTitleDisplayMode(.inline)
            // Системная back-кнопка (и свайп назад) — стандарт; кастомная
            // стрелка с подтверждением появляется только при несохранённых
            // изменениях (паритет BackHandler, design Decision 3): скрытие
            // системной кнопки отключает и поп-жест.
            .navigationBarBackButtonHidden(uiState.hasUnsavedChanges)
            .toolbar {
                if uiState.hasUnsavedChanges {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: attemptClose) {
                            Image(systemName: "chevron.backward")
                                .accessibilityLabel(String(localized: "back"))
                        }
                    }
                }
                // Настройки видимости полей — единственная точка входа
                // на экран настроек (паритет actions TopAppBar)
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                            .accessibilityLabel(String(localized: "entry_settings_content_description"))
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                saveBottomBar
            }
            .alert(
                String(localized: "entry_confirm_close_dialog_title"),
                isPresented: $showConfirmDialog
            ) {
                Button(String(localized: "entry_confirm_close"), role: .destructive) {
                    showConfirmDialog = false
                    onBackClick()
                }
                Button(String(localized: "cancel"), role: .cancel) {
                    showConfirmDialog = false
                }
            } message: {
                Text(String(localized: "entry_confirm_close_dialog_message"))
            }
    }

    private func attemptClose() {
        // Подтверждение только при «есть что терять» (design Decision 1)
        if uiState.hasUnsavedChanges {
            showConfirmDialog = true
        } else {
            onBackClick()
        }
    }

    /// Скроллящаяся форма ввода (паритет `EntryCreateForm`): поля
    /// выполнения — только после выбора упражнения; видимость подходов и
    /// веса подчиняется настройкам, типозависимое поле — всегда.
    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                exerciseField

                if uiState.selectedExercise != nil {
                    if uiState.isSetsFieldVisible {
                        labeledTextField(
                            label: String(localized: "entry_field_sets"),
                            text: Binding(
                                get: { uiState.setsText },
                                set: { onSetsChange($0) }
                            ),
                            keyboard: .numberPad
                        )
                    }

                    measuredByField

                    if uiState.isWeightFieldVisible {
                        labeledTextField(
                            label: String(localized: "entry_field_weight"),
                            text: Binding(
                                get: { uiState.weightText },
                                set: { onWeightChange($0) }
                            ),
                            keyboard: .decimalPad
                        )
                    }
                }

                if uiState.isDateFieldVisible {
                    DatePicker(
                        String(localized: "entry_field_date"),
                        selection: Binding(
                            // Интероп-мост Kotlin LocalDate → Foundation Date:
                            // компоненты даты в текущем календаре (обратная
                            // конвертация Date → LocalDate — в onDateChange VM).
                            get: {
                                let components = uiState.date.toNSDateComponents()
                                return Calendar.current.date(from: components) ?? Date()
                            },
                            set: { onDateChange($0) }
                        ),
                        in: Date.distantPast ... endOfOpenDay,
                        displayedComponents: .date
                    )
                }

                if uiState.isTimeFieldVisible {
                    DatePicker(
                        String(localized: "entry_field_time"),
                        selection: timeBinding,
                        displayedComponents: .hourAndMinute
                    )
                }

                if uiState.isCommentFieldVisible {
                    labeledTextField(
                        label: String(localized: "entry_field_comment"),
                        text: Binding(
                            get: { uiState.comment },
                            set: { onCommentChange($0) }
                        )
                    )
                }
            }
            .padding(16)
        }
    }

    /// Типозависимое поле (design Decision 2): REPS → «Повторы»,
    /// TIME → «Длительность», упражнение не выбрано — поля нет.
    @ViewBuilder
    private var measuredByField: some View {
        let measuredBy = uiState.selectedExercise?.measuredBy
        if measuredBy == ExerciseMeasuredBy.reps {
            labeledTextField(
                label: String(localized: "entry_field_reps"),
                text: Binding(
                    get: { uiState.repsText },
                    set: { onRepsChange($0) }
                ),
                keyboard: .numberPad
            )
        } else if measuredBy == ExerciseMeasuredBy.time {
            durationField
        }
    }

    /// Выпадающий список упражнений каталога (паритет
    /// `ExerciseDropdownField`): меню с опциями каталога.
    private var exerciseField: some View {
        Menu {
            ForEach(uiState.exercises, id: \.id) { exercise in
                Button(exercise.name) {
                    onExerciseChange(exercise)
                }
            }
        } label: {
            outlinedFieldBox(
                label: String(localized: "entry_field_exercise"),
                content: {
                    Text(uiState.selectedExercise?.name ?? String(localized: "entry_hint_select_exercise"))
                        .foregroundStyle(uiState.selectedExercise == nil ? .secondary : .primary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            )
        }
    }

    /// Выпадающий список длительности (паритет `DurationDropdownField`):
    /// значения 5..3600 с шагом 5, отображение через форматтер длительности.
    private var durationField: some View {
        Menu {
            ForEach(Array(stride(from: 5, through: 3600, by: 5)), id: \.self) { seconds in
                Button(DurationFormatter.formatDurationLocalized(Int32(seconds))) {
                    onDurationChange(Int32(seconds))
                }
            }
        } label: {
            outlinedFieldBox(
                label: String(localized: "entry_field_duration"),
                content: {
                    Text(
                        uiState.durationSec.map { DurationFormatter.formatDurationLocalized($0) }
                            ?? String(localized: "entry_duration_not_selected")
                    )
                    .foregroundStyle(uiState.durationSec == nil ? .secondary : .primary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            )
        }
    }

    /// Текстовое поле с подписью (паритет `NumberEntryField`): на Android
    /// у поля только плавающий label без placeholder — подпись живёт
    /// сверху (стиль `outlinedFieldBox`), поле ввода остаётся пустым,
    /// новые тексты не вводятся. Санитайзинг — на стороне VM.
    private func labeledTextField(
        label: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("", text: text)
                .keyboardType(keyboard)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(label)
        }
    }

    /// Рамочное поле в стиле OutlinedTextField: подпись сверху, контент
    /// внутри рамки (паритет M3-поля readOnly-дропдаунов).
    private func outlinedFieldBox(
        label: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                content()
                Spacer(minLength: 8)
            }
            .padding(12)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
            )
        }
    }

    /// Binding времени из компонентов час/минута состояния (паритет
    /// `TimeField` + клэмп на момент открытия — на стороне VM).
    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                calendar.date(
                    bySettingHour: Int(uiState.hour),
                    minute: Int(uiState.minute),
                    second: 0,
                    of: Date()
                ) ?? Date()
            },
            set: { newDate in
                let components = calendar.dateComponents([.hour, .minute], from: newDate)
                onTimeChange(
                    Int32(components.hour ?? 0),
                    Int32(components.minute ?? 0)
                )
            }
        )
    }

    /// Нижняя панель (паритет `SaveBottomBar`): кнопка «Сохранить», под
    /// ней подсказки `entry_hint_*` (только при неактивной кнопке) и
    /// ошибка сохранения.
    private var saveBottomBar: some View {
        VStack(spacing: 4) {
            Button(action: onSaveClick) {
                Text(String(localized: "entry_save"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!uiState.canSave)

            saveHints

            if uiState.isSaveError {
                Text(String(localized: "entry_save_error"))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// Блок подсказок (паритет `SaveHintsSection`): «запись удалена» в
    /// edit-режиме плюс первая невыполненная подсказка — инвариант
    /// «кнопка неактивна И подсказка».
    @ViewBuilder
    private var saveHints: some View {
        if uiState.isEntryMissing {
            Text(String(localized: "entry_hint_entry_missing"))
                .font(.caption)
        }
        let hintKey = saveHintKey
        if let hintKey, !uiState.canSave {
            Text(NSLocalizedString(hintKey, comment: ""))
                .font(.caption)
        }
    }

    /// Какая подсказка объясняет неактивность кнопки (паритет `hintResId`
    /// when-цепочки в `SaveHintsSection`); `nil` — подсказки нет.
    private var saveHintKey: String? {
        guard let exercise = uiState.selectedExercise else {
            return "entry_hint_select_exercise"
        }
        if exercise.measuredBy == ExerciseMeasuredBy.reps,
           Int(uiState.repsText) == nil
        {
            return "entry_hint_fill_reps"
        }
        if exercise.measuredBy == ExerciseMeasuredBy.time, uiState.durationSec == nil {
            return "entry_hint_select_duration"
        }
        if (Int(uiState.setsText) ?? 0) < 1 {
            return "entry_hint_fill_sets"
        }
        return nil
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

private extension EntryCreateScreenContent {
    /// Форма превью: поля `date`/`openMomentMillis` UiState не имеют
    /// дефолтов в memberwise-инициализаторе — подставляем сегодняшнюю
    /// локальную дату и момент открытия (интероп-мост Foundation Date →
    /// Kotlin LocalDate в системной зоне, паритет onDateChange VM).
    static func previewFormState(
        exercises: [Exercise] = [],
        selectedExercise: Exercise? = nil,
        setsText: String = "1",
        repsText: String = "",
        weightText: String = "0"
    ) -> EntryCreateUiState {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return EntryCreateUiState(
            exercises: exercises,
            selectedExercise: selectedExercise,
            setsText: setsText,
            repsText: repsText,
            weightText: weightText,
            date: LocalDate(
                year: Int32(components.year ?? 1970),
                month: Int32(components.month ?? 1),
                day: Int32(components.day ?? 1)
            ),
            openMomentMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
    }

    /// REPS-упражнение фикстуры.
    static func previewRepsExercise() -> Exercise {
        Exercise(
            id: 1,
            name: "Отжимания",
            category: "PUSH",
            isCustom: false,
            comment: nil,
            createdAt: 0,
            measuredBy: ExerciseMeasuredBy.reps,
            isArchived: false,
            iconNumber: nil
        )
    }

    /// TIME-упражнение фикстуры.
    static func previewTimeExercise() -> Exercise {
        Exercise(
            id: 2,
            name: "Планка",
            category: "CORE",
            isCustom: false,
            comment: nil,
            createdAt: 0,
            measuredBy: ExerciseMeasuredBy.time,
            isArchived: false,
            iconNumber: nil
        )
    }
}

#Preview("Новая запись — пустая форма (светлая)") {
    NavigationStack {
        EntryCreateScreenContent(uiState: EntryCreateScreenContent.previewFormState())
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новая запись — пустая форма (тёмная)") {
    NavigationStack {
        EntryCreateScreenContent(uiState: EntryCreateScreenContent.previewFormState())
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новая запись — REPS выбрано (светлая)") {
    NavigationStack {
        EntryCreateScreenContent(
            uiState: EntryCreateScreenContent.previewFormState(
                exercises: [EntryCreateScreenContent.previewRepsExercise()],
                selectedExercise: EntryCreateScreenContent.previewRepsExercise(),
                setsText: "4",
                repsText: "12",
                weightText: "5"
            )
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Новая запись — TIME не выбрана длительность (тёмная)") {
    NavigationStack {
        EntryCreateScreenContent(
            uiState: EntryCreateScreenContent.previewFormState(
                exercises: [EntryCreateScreenContent.previewTimeExercise()],
                selectedExercise: EntryCreateScreenContent.previewTimeExercise()
            )
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
