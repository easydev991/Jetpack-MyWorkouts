import Foundation
import SharedKit

/// Стаб-флоу с фиксированным снимком: VM подписывается на 4 потока
/// репозитория (паритет combine в Android-VM) — каждый отдаёт значение
/// один раз и завершает сбор.
final class SnapshotFlow: NSObject, Flow {
    private let value: Any?

    init(value: Any?) {
        self.value = value
    }

    func collect(
        collector: FlowCollector,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        collector.emit(value: value) { _ in completionHandler(nil) }
    }
}
