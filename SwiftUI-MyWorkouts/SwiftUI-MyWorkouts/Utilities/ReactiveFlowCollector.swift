import Foundation
import SharedKit

/// Постоянный коллектор реактивного потока: каждая эмиссия уходит в
/// `onValue` на MainActor (обновление @Observable-состояния VM).
/// `isStopped` (best effort при deinit VM) останавливает Kotlin-сбор на
/// следующей эмиссии — прямой отмены collect из Swift без SKIE нет.
final nonisolated class ReactiveFlowCollector: NSObject, FlowCollector {
    static let stop = NSError(domain: "com.myworkouts.ios.flow-reactive", code: 0)

    /// Обработчик эмиссий; выставляется VM сразу после создания — замыкание
    /// на self возможно только после инициализации всех свойств.
    var onValue: ((Any?) -> Void)?

    var isStopped = false

    func emit(value: Any?, completionHandler: @escaping (Error?) -> Void) {
        if isStopped {
            completionHandler(Self.stop)
            return
        }
        let value = value
        Task { @MainActor in self.onValue?(value) }
        completionHandler(nil)
    }
}
