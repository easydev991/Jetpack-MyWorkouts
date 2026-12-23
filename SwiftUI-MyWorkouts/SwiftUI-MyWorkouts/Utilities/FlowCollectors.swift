import Foundation
import SharedKit

// MARK: - Интероп-помощники Flow (без SKIE, design D3)

/// Коллектор «первого значения» Flow (паритет Kotlin `flow.first()`):
/// Room/DataStore-флоу сами не завершаются, поэтому после первого значения
/// сбор останавливается sentinel-ошибкой из emit — collect завершается,
/// корутина не висит. Критерий успеха — didEmit.
/// @unchecked Sendable: записи didEmit/value — в emit до sentinel-завершения
/// collect, чтение — в его завершении (happens-before по цепочке коллбэков).
final nonisolated class FlowFirstValueCollector: NSObject, FlowCollector, @unchecked Sendable {
    static let stop = NSError(domain: "com.myworkouts.ios.flow-first-value", code: 0)

    private(set) var didEmit = false
    private(set) var value: Any?

    func emit(value: Any?, completionHandler: @escaping (Error?) -> Void) {
        self.value = value
        didEmit = true
        completionHandler(Self.stop)
    }
}

/// Ожидание первого значения Flow (namespace со static-функциями, паритет
/// DurationFormatter): `nil`, если поток не эмитил (сбой сбора). Широко
/// используется VM (чтение начального состояния) и unit-тестами.
enum FlowCollectors {
    static func firstFlowValue(of flow: any Flow) async -> Any? {
        await withCheckedContinuation { continuation in
            let collector = FlowFirstValueCollector()
            flow.collect(collector: collector) { _ in
                continuation.resume(returning: collector.didEmit ? collector.value : nil)
            }
        }
    }
}
