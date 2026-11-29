import SharedKit
@testable import SwiftUI_MyWorkouts
import Testing

/// Тесты телеметрии и review-порта на моках seam-протоколов (tasks.md 3.2,
/// design D5). Реальный Firebase SDK не трогается: маппинг событий
/// проверяется инжектированным моком `FirebaseAnalyticsLogging`,
/// делегирование Crashlytics — моком `CrashlyticsRecording`; запуск
/// review-флоу — по флагу `ReviewRequestService` (показ формы —
/// view-модификатор на корне, из unit-тестов невидим). Паритет Android
/// `FirebaseAnalyticsProvider.kt` / `FirebaseCrashReporter.kt`; wire-имена
/// событий и параметров — имена констант Kotlin-enum (аналитика
/// `AnalyticsEvent.kt`).
@MainActor
struct TelemetryPortsTests {
    // MARK: - Маппинг AnalyticsEvent в события Firebase (tasks.md 3.2, п.1)

    @Test("ScreenView маппится в событие screen_view с именем экрана")
    func screenViewMapsToScreenViewEventWithScreenName() throws {
        let logger = MockFirebaseAnalyticsLogging()
        let provider = FirebaseAnalyticsProvider(logger: logger)

        provider.log(event: .ScreenView(screen: .MainScreen))

        #expect(logger.eventName == "screen_view")
        let parameters = try #require(logger.parameters, "Параметры screen_view должны быть сняты")
        #expect(parameters["screen_name"] == "MainScreen")
        #expect(parameters.count == 1, "У screen_view нет других параметров")
    }

    @Test("UserAction маппится в user_action с action и value")
    func userActionMapsToActionAndValue() throws {
        let logger = MockFirebaseAnalyticsLogging()
        let provider = FirebaseAnalyticsProvider(logger: logger)

        provider.log(event: .UserAction(action: .SELECT_THEME, value: "dark"))

        #expect(logger.eventName == "user_action")
        let parameters = try #require(logger.parameters, "Параметры user_action должны быть сняты")
        #expect(parameters["action"] == "SELECT_THEME")
        #expect(parameters["value"] == "dark")
        #expect(parameters.count == 2)
    }

    @Test("UserAction без значения опускает ключ value")
    func userActionWithoutValueOmitsValueKey() throws {
        let logger = MockFirebaseAnalyticsLogging()
        let provider = FirebaseAnalyticsProvider(logger: logger)

        provider.log(event: .UserAction(action: .CREATE, value: nil))

        #expect(logger.eventName == "user_action")
        let parameters = try #require(logger.parameters, "Параметры user_action должны быть сняты")
        #expect(parameters["action"] == "CREATE")
        #expect(parameters["value"] == nil, "Ключ value не должен появляться без значения")
    }

    @Test("AppError маппится в operation и error_domain — класс исключения (паритет javaClass.name на Android)")
    func appErrorMapsToOperationAndErrorDomain() throws {
        let logger = MockFirebaseAnalyticsLogging()
        let provider = FirebaseAnalyticsProvider(logger: logger)
        let throwable = KotlinThrowable()

        provider.log(event: .AppError(operation: .DELETE_EXERCISE, throwable: throwable))

        #expect(logger.eventName == "app_error")
        let parameters = try #require(logger.parameters, "Параметры app_error должны быть сняты")
        #expect(parameters["operation"] == "DELETE_EXERCISE")
        #expect(parameters["error_domain"] == NSStringFromClass(type(of: throwable)))
        #expect(parameters.count == 2)
    }

    @Test("ReviewAutoRequest с исходом ERROR маппится в outcome и error_type")
    func reviewAutoRequestErrorMapsToOutcomeAndErrorType() throws {
        let logger = MockFirebaseAnalyticsLogging()
        let provider = FirebaseAnalyticsProvider(logger: logger)

        provider.log(event: .ReviewAutoRequest(outcome: .ERROR, errorType: .unknown))

        #expect(logger.eventName == "review_auto_request")
        let parameters = try #require(logger.parameters, "Параметры review_auto_request должны быть сняты")
        #expect(parameters["outcome"] == "ERROR")
        #expect(parameters["error_type"] == "UNKNOWN")
        #expect(parameters.count == 2)
    }

    @Test("ReviewAutoRequest с исходом SHOWN опускает error_type")
    func reviewAutoRequestShownOmitsErrorType() throws {
        let logger = MockFirebaseAnalyticsLogging()
        let provider = FirebaseAnalyticsProvider(logger: logger)

        provider.log(event: .ReviewAutoRequest(outcome: .SHOWN, errorType: nil))

        #expect(logger.eventName == "review_auto_request")
        let parameters = try #require(logger.parameters, "Параметры review_auto_request должны быть сняты")
        #expect(parameters["outcome"] == "SHOWN")
        #expect(parameters["error_type"] == nil, "У исхода SHOWN не должно быть error_type")
    }

    // MARK: - Делегирование CrashReporter в Crashlytics (tasks.md 3.2, п.2)

    @Test("logException с сообщением ставит error_message и записывает исключение в Crashlytics")
    func logExceptionWithMessageSetsErrorMessageAndRecords() throws {
        let crashlytics = MockCrashlyticsRecording()
        let reporter = FirebaseCrashReporter(crashlytics: crashlytics)
        let throwable = KotlinThrowable()

        reporter.logException(throwable: throwable, message: "deleteEntry упал")

        #expect(crashlytics.customValues.count == 1)
        let custom = try #require(crashlytics.customValues.first, "Кастомный ключ установлен")
        #expect(custom.key == "error_message")
        #expect(custom.value == "deleteEntry упал")
        #expect(crashlytics.recordedErrors.count == 1, "Исключение должно быть записано в Crashlytics")
    }

    @Test("logException без сообщения не ставит кастомный ключ")
    func logExceptionWithoutMessageRecordsWithoutCustomKey() {
        let crashlytics = MockCrashlyticsRecording()
        let reporter = FirebaseCrashReporter(crashlytics: crashlytics)

        reporter.logException(throwable: KotlinThrowable(), message: nil)

        #expect(crashlytics.customValues.isEmpty, "Без message кастомный ключ не ставится")
        #expect(crashlytics.recordedErrors.count == 1)
    }

    // MARK: - ReviewFlowLauncher поверх флага запроса (tasks.md 3.2, п.3)

    @Test("launch ставит флаг отложенного запроса и возвращает исход Shown")
    func launchSetsPendingFlagAndReturnsShown() async throws {
        let service = ReviewRequestService()
        let launcher = StoreReviewFlowLauncher(service: service)
        try #require(!service.pendingReviewRequest, "До запуска флаг должен быть сброшен")

        // Мост completionHandler → async (проверка исхода — после колбэка).
        let (outcome, launchError) = await withCheckedContinuation { (continuation: CheckedContinuation<
            (ReviewFlowOutcome?, Error?),
            Never
        >) in
            launcher.launch { result, error in
                continuation.resume(returning: (result, error))
            }
        }

        try #require(launchError == nil, "Успешный запуск не возвращает ошибки")
        #expect(service.pendingReviewRequest, "Запрос должен быть поставлен в очередь")
        #expect(outcome is ReviewFlowOutcomeShown, "Ожидается ReviewFlowOutcome.Shown, получено: \(String(describing: outcome))")
    }

    @Test("markReviewRequested снимает флаг после постановки в очередь")
    func markReviewRequestedResetsPendingFlag() {
        let service = ReviewRequestService()
        service.requestReview()
        #expect(service.pendingReviewRequest, "После requestReview флаг выставлен")

        service.markReviewRequested()
        #expect(!service.pendingReviewRequest, "После сброса флаг снят — повторного показа не будет")
    }
}

// MARK: - Моки seam-протоколов (MainActor — паритет SWIFT_DEFAULT_ACTOR_ISOLATION app-таргета)

/// Мок seam-логгера Firebase Analytics: фиксирует последнее событие.
@MainActor
private final class MockFirebaseAnalyticsLogging: FirebaseAnalyticsLogging {
    private(set) var eventName: String?
    private(set) var parameters: [String: String]?

    func logEvent(_ name: String, parameters: [String: String]?) {
        eventName = name
        self.parameters = parameters
    }
}

/// Мок seam-обёртки Crashlytics: фиксирует custom values и записи ошибок.
@MainActor
private final class MockCrashlyticsRecording: CrashlyticsRecording {
    private(set) var customValues: [(key: String, value: String)] = []
    private(set) var recordedErrors: [Error] = []

    func setCustomValue(_ value: String, forKey key: String) {
        customValues.append((key: key, value: value))
    }

    func record(_ error: Error) {
        recordedErrors.append(error)
    }
}
