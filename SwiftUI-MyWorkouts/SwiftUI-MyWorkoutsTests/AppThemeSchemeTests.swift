import SharedKit
import SwiftUI
@testable import SwiftUI_MyWorkouts
import Testing

/// Unit-тесты `AppThemeScheme` (гейт 8.1, пункт чек-листа «тема»):
/// маппинг выбранной темы в схему корня — паритет `AppTheme.isDark`
/// (AppTheme.kt:27): LIGHT/DARK — принудительная схема, SYSTEM —
/// системная (nil).
struct AppThemeSchemeTests {
    struct ThemeCase {
        let theme: AppTheme
        let expected: ColorScheme?
    }

    static let cases: [ThemeCase] = [
        ThemeCase(theme: .light, expected: .light),
        ThemeCase(theme: .dark, expected: .dark),
        ThemeCase(theme: .system, expected: nil)
    ]

    @Test("Выбранная тема маппится в схему корня: light→light, dark→dark, system→системная (nil)", arguments: cases)
    func themeMapsToRootColorScheme(themeCase: ThemeCase) {
        #expect(AppThemeScheme.colorScheme(for: themeCase.theme) == themeCase.expected)
    }
}
