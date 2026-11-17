import SwiftUI
import UniformTypeIdentifiers

/// Обёртка `UIDocumentPickerViewController` над операциями бэкапа
/// (tasks.md 6.4, паритет SAF-лаунчеров Android `CreateDocument`/
/// `OpenDocument`). Экспорт: пикер работает в режиме `asCopy: true` —
/// система сама копирует temp-файл с ПОЛНЫМ JSON (его пишет
/// `AppDataViewModel.exportBackupToTemp` до показа пикера) в назначение;
/// в отличие от Android, файл после выбора не открывается лямбдой
/// use-case'а — прав записи в возвращённый URL приложение не имеет.
/// Импорт: копия документа в контейнер приложения
/// (`forOpeningContentTypes` с `asCopy: true` — файл доступен без
/// security scope). Отмена пикера — no-op без запуска операции
/// (design Risks: `uri == null`).
struct BackupDocumentPicker: UIViewControllerRepresentable {
    /// Режим пикера (паритет лаунчеров Android-экрана).
    enum Mode {
        /// Диалог сохранения копии (паритет `CreateDocument("application/json")`);
        /// `documentUrl` — временный файл-заготовка с именем копии.
        case exportBackup(documentUrl: URL)

        /// Выбор файла копии с копированием в контейнер (паритет `OpenDocument`).
        case restoreBackup
    }

    let mode: Mode
    /// Файл выбран (URL адресата для экспорта / копии для импорта).
    let onPick: (URL) -> Void
    /// Пикер закрыт без выбора — возвращает sheet-биндинг (no-op операции).
    let onCancel: () -> Void

    init(
        mode: Mode,
        onPick: @escaping (URL) -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self.mode = mode
        self.onPick = onPick
        self.onCancel = onCancel
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = switch mode {
        case let .exportBackup(documentUrl):
            // asCopy: true — пикер копирует готовый temp-файл в назначение
            // сам; режим in-place (asCopy: false) на iOS 27 не материализует
            // sheet (пустой белый экран — проверено на симуляторе). Прав
            // записи в возвращённый URL приложение не имеет, поэтому JSON
            // пишется в temp до показа пикера (exportBackupToTemp VM).
            UIDocumentPickerViewController(forExporting: [documentUrl], asCopy: true)
        case .restoreBackup:
            UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_: UIDocumentPickerViewController, context _: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: (URL) -> Void
        private let onCancel: () -> Void

        init(
            onPick: @escaping (URL) -> Void,
            onCancel: @escaping () -> Void
        ) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(
            _: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            guard let url = urls.first else { return }
            onPick(url)
        }

        func documentPickerWasCancelled(_: UIDocumentPickerViewController) {
            // Отмена — no-op операции (design Risks), только sheet-биндинг
            onCancel()
        }
    }
}
