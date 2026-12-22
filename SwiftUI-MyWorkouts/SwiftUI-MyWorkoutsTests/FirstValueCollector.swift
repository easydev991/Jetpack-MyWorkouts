import Foundation
import SharedKit

/// Собирает первую эмиссию Flow и завершает сбор ошибкой: Room-Flow
/// никогда не завершается сам — collect с ожиданием полного завершения
/// зависнет тест (tasks.md 2.2). Ошибка завершения collect — ожидаемая
/// часть механизма: emit, завершившийся ошибкой, останавливает upstream.
final class FirstValueCollector: NSObject, FlowCollector {
    private static let stopError = NSError(
        domain: "DatabaseInteropSmokeTests.FirstValueCollector",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Сбор остановлен после первой эмиссии"]
    )

    private let firstEmitted = DispatchSemaphore(value: 0)
    private(set) var firstValue: Any?

    func emit(value: Any?, completionHandler: @escaping (Error?) -> Void) {
        if firstValue == nil {
            firstValue = value
            firstEmitted.signal()
        }
        completionHandler(Self.stopError)
    }

    /// Ожидает первую эмиссию; `true` — значение пришло.
    func waitForFirst(timeout: TimeInterval) -> Bool {
        firstEmitted.wait(timeout: .now() + timeout) == .success
    }
}
