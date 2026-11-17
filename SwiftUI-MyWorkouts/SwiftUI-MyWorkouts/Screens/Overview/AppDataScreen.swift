import SharedKit
import SwiftUI

/// Экран «Данные приложения» (tasks.md 6.4, паритет AppDataScreen.kt):
/// создание резервной копии, восстановление слиянием и удаление всех
/// данных. Пикеры — `UIDocumentPickerViewController` поверх общих
/// use-case'ов (`BackupDocumentPicker`); отмена пикера — no-op. Экспорт
/// и удаление скрыты без данных пользователя; `isBusy` блокирует все
/// кнопки (спека app-data-management «Результаты операций»).
struct AppDataScreen: View {
    @State private var viewModel: AppDataViewModel

    /// Пикер экспорта/импорта представлен sheet'ом (паритет SAF-лаунчеров).
    @State private var isExportPickerActive = false
    @State private var isRestorePickerActive = false

    /// Temp-файл с полным JSON бэкапа: экспортный пикер работает в режиме
    /// `asCopy: true` — система копирует ГОТОВЫЙ файл в назначение.
    @State private var exportDocumentUrl: URL?

    /// Диалог подтверждения массового удаления (паритет DeleteAllDialog).
    @State private var isDeleteDialogVisible = false

    init(viewModel: AppDataViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        AppDataScreenContent(
            hasData: viewModel.uiState.hasData,
            isBusy: viewModel.uiState.isBusy,
            onExportClick: prepareExport,
            onRestoreClick: { isRestorePickerActive = true },
            onDeleteClick: { isDeleteDialogVisible = true }
        )
        .sheet(isPresented: $isExportPickerActive) {
            if let exportDocumentUrl {
                BackupDocumentPicker(
                    mode: .exportBackup(documentUrl: exportDocumentUrl),
                    onPick: { _ in
                        // Пикер сначала закрывает sheet (SwiftUI синхронит
                        // isPresented и зовёт onDismiss), и только потом
                        // отдаёт didPick — поэтому успех публикуется здесь,
                        // а не в onDismiss. Микрозадержка: алерт, запрошенный
                        // одновременно с доигрывающей dismiss-анимацией (под
                        // -uiTest ускоренной), UIKit дропает молча
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 500_000_000)
                            viewModel.completeExportSuccess()
                        }
                    },
                    onCancel: {
                        // Отмена — no-op операции (design Risks); sheet
                        // закрывает сам пикер
                    }
                )
            }
        }
        .sheet(isPresented: $isRestorePickerActive) {
            BackupDocumentPicker(
                mode: .restoreBackup,
                onPick: { url in
                    isRestorePickerActive = false
                    viewModel.restoreFromBackup(from: url)
                },
                onCancel: { isRestorePickerActive = false }
            )
        }
        .confirmationDialog(
            NSLocalizedString("delete_all_dialog_text", comment: ""),
            isPresented: $isDeleteDialogVisible,
            titleVisibility: .visible
        ) {
            Button(
                NSLocalizedString("delete", comment: ""),
                role: .destructive,
                action: viewModel.deleteAllData
            )
            Button(NSLocalizedString("cancel", comment: ""), role: .cancel) {}
        }
        // Одноразовый результат операции — алерт с системной кнопкой
        // «OK» (паритет Toast), после показа канал сбрасывается (паритет
        // clearResult)
        .alert(
            viewModel.uiState.result.map(resultMessage) ?? "",
            isPresented: Binding(
                get: { viewModel.uiState.result != nil },
                set: { shown in
                    if !shown {
                        viewModel.clearResult()
                    }
                }
            )
        ) {}
    }

    /// Готовит экспорт: пишет полный JSON в temp-файл с именем копии
    /// (паритет имени `myworkouts-backup-<date>.json` в
    /// `exportLauncher.launch`) и по успеху открывает пикер «сохранить
    /// копию»; система скопирует готовый файл в назначение. Сбой —
    /// алерт ошибки по общему каналу `result` VM, пикер не открывается.
    ///
    /// Штамп имени — с точностью до секунды: дневное имя
    /// (`myworkouts-backup-<date>.json`, паритет Android) на iOS при
    /// повторном экспорте за день заставляет Files показывать диалог
    /// замены файла (SAF на Android заменяет молча) — уникальный штамп
    /// убирает лишний диалог.
    private func prepareExport() {
        let stamp = Self.exportStampFormatter.string(from: .now)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("myworkouts-backup-\(stamp).json")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        viewModel.exportBackupToTemp(url) {
            exportDocumentUrl = url
            isExportPickerActive = true
        }
    }

    /// Машинный формат штампа имени копии (`yyyy-MM-dd-HH-mm-ss`).
    private static let exportStampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HH-mm-ss"
        return formatter
    }()

    /// Локализованное сообщение по одноразовому результату (паритет
    /// маппинга textResId в AppDataScreen.kt).
    private func resultMessage(_ result: AppDataResult) -> String {
        switch result {
        case .exported: NSLocalizedString("backup_created", comment: "")
        case .restored: NSLocalizedString("backup_restored", comment: "")
        case .deleted: NSLocalizedString("all_data_deleted", comment: "")
        case .errorExport: NSLocalizedString("error_export_failed", comment: "")
        case .errorInvalidFile: NSLocalizedString("error_invalid_backup", comment: "")
        case .errorImport: NSLocalizedString("error_import_failed", comment: "")
        case .errorDelete: NSLocalizedString("error_delete_failed", comment: "")
        }
    }
}

/// Контент экрана «Данные приложения» без ViewModel (паритет
/// `AppDataScreenContent`): используется для превью в изоляции.
///
/// Вёрстка — системный паттерн экрана операций: центрированный плоский
/// стек кнопок `.borderedProminent` (интервал 16), порядок — экспорт →
/// восстановление → удаление; экспорт и удаление видны только при
/// наличии данных (появление/скрытие анимируется по `hasData`),
/// удаление — destructive-роль (красная заливка).
struct AppDataScreenContent: View {
    let hasData: Bool
    let isBusy: Bool
    let onExportClick: () -> Void
    let onRestoreClick: () -> Void
    let onDeleteClick: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            if hasData {
                Button(
                    NSLocalizedString("create_backup", comment: ""),
                    action: onExportClick
                )
                .disabled(isBusy)
            }

            Button(
                NSLocalizedString("restore_from_backup", comment: ""),
                action: onRestoreClick
            )
            .disabled(isBusy)

            if hasData {
                Button(
                    NSLocalizedString("delete_all_data", comment: ""),
                    role: .destructive,
                    action: onDeleteClick
                )
                .disabled(isBusy)
            }
        }
        .buttonStyle(.borderedProminent)
        .animation(.default, value: hasData)
        .navigationTitle(NSLocalizedString("app_data", comment: ""))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Превью (светлая + тёмная, locale ru)

#Preview("Данные приложения — светлая") {
    NavigationStack {
        AppDataScreenContent(
            hasData: true,
            isBusy: false,
            onExportClick: {},
            onRestoreClick: {},
            onDeleteClick: {}
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("Данные приложения — тёмная") {
    NavigationStack {
        AppDataScreenContent(
            hasData: true,
            isBusy: false,
            onExportClick: {},
            onRestoreClick: {},
            onDeleteClick: {}
        )
    }
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}
