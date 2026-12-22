@testable import SwiftUI_MyWorkouts

/// Мок seam-обёртки Crashlytics: фиксирует custom values и записи ошибок.
@MainActor
final class MockCrashlyticsRecording: CrashlyticsRecording {
    private(set) var customValues: [(key: String, value: String)] = []
    private(set) var recordedErrors: [Error] = []

    func setCustomValue(_ value: String, forKey key: String) {
        customValues.append((key: key, value: value))
    }

    func record(_ error: Error) {
        recordedErrors.append(error)
    }
}
