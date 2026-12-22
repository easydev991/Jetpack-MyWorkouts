import Foundation
import SharedKit

/// Стаб-коллектор первой эмиссии: значение сохраняется, upstream
/// останавливается ошибкой из emit (паттерн DatabaseInteropSmokeTests).
final class FirstEmissionCollector: FlowCollector {
    private static let stopError = NSError(
        domain: "ConstraintViolationTests.FirstEmissionCollector",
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

    func waitForFirst(timeout: TimeInterval) -> Bool {
        firstEmitted.wait(timeout: .now() + timeout) == .success
    }
}
