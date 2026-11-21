import Foundation
import SharedKit

/// Исход suspend-вызова ядра без SKIE (design D9, tasks.md 12.1): пара
/// «значение | ошибка» канала завершения — failure приходит либо NSError
/// (бросок через мост), либо неразвёрнутым opaque Result-боксом
/// «Failure(...Exception...)» (значение из бокса недоступно — прецедент
/// DatabaseInteropSmokeTests). Единое правило дискриминации для всех VM:
/// паритет Android — один `Throwable` и в Crashlytics, и в аналитику.
/// nonisolated — чистые вычисления над парой «значение | ошибка» без
/// состояния (дефолтная MainActor-изоляция таргета здесь не нужна).
nonisolated struct CoreOutcome {
    private let error: (any Error)?
    private let outcome: Any?

    init(error: (any Error)?, outcome: Any?) {
        self.error = error
        self.outcome = outcome
    }

    /// Признак сбоя: NSError-канал либо бокс с префиксом «Failure(»
    /// (возвращённый Result.failure); Success-бокс и пустой исход — успех.
    var isFailure: Bool {
        if error != nil {
            return true
        }
        guard let outcome else { return false }
        return String(describing: outcome).hasPrefix("Failure(")
    }

    /// Описание исхода для строковых проверок и логов: имя класса
    /// исключения (NSError с `kotlinException`), иначе описание канала —
    /// в бокс-канале класс исключения виден только текстом.
    var exceptionDescription: String {
        if let nsError = error as NSError?, let exception = nsError.kotlinException {
            return String(describing: type(of: exception))
        }
        return rawDescription
    }

    /// KotlinThrowable для телеметрии: оригинал из NSError-канала либо
    /// синтез из описания канала (паритет Android — один Throwable в оба
    /// канала телеметрии). В бокс-канале класс синтезированного —
    /// KotlinThrowable, имя исходного класса остаётся в message.
    var throwable: KotlinThrowable {
        if let nsError = error as NSError?,
           let exception = nsError.kotlinException as? KotlinThrowable
        {
            return exception
        }
        return KotlinThrowable(message: rawDescription)
    }

    /// Признак исключения указанного типа: `contains` по описанию
    /// (`error is X` для NSError-канала, единственно возможная строковая
    /// проверка для бокс-канала).
    func isException(named name: String) -> Bool {
        exceptionDescription.contains(name)
    }

    /// «Сырое» описание канала: NSError (без kotlinException) либо бокс;
    /// пустой исход описывается как «nil».
    private var rawDescription: String {
        error.map(String.init(describing:)) ?? String(describing: outcome)
    }
}
