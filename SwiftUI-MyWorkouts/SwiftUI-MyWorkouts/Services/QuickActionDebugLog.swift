#if DEBUG
import Foundation

/// Файловый диагностический лог канала доставки quick action (tasks.md 9.3):
/// лог-стор симулятора ненадёжен для `Logger.debug` сторонних процессов
/// (строки не переживают ротацию/чтение через `log show`), файл в
/// Documents читается напрямую из контейнера. Только диагностика прогона
/// владельца — на файловую производительность не влияет (append редкий).
@MainActor
enum QuickActionDebugLog {
    static func append(_ message: String) {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first
        guard let file = docs?.appendingPathComponent("quickaction.log") else { return }
        let line = "\(Date().timeIntervalSince1970) \(message)\n"
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? line.write(to: file, atomically: true, encoding: .utf8)
        }
    }
}
#endif
