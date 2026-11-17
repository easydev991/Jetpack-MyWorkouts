import SwiftUI

// MARK: - Environment-ключ аналитики (environment-DI, follow-up 8)

extension EnvironmentValues {
    /// Провайдер аналитики для прямых вызовов view-слоя (экранные
    /// tap-события MainScreen/MoreScreen/ExercisesScreen; события VM —
    /// через инъекцию параметром, environment им не нужен). Инъекция —
    /// в корне окна (`SwiftUI_MyWorkoutsApp`), чтение —
    /// `@Environment(\.analyticsService)`.
    ///
    /// Дефолт — Noop: превью и isolated-рендеры экранов без инъекции не
    /// падают (паритет Noop-провайдера debug-сборки); в приложении ключ
    /// всегда переопределяется выбором провайдера из `AppDependencies`.
    @Entry var analyticsService: any AnalyticsProvider = NoopAnalyticsProvider()
}
