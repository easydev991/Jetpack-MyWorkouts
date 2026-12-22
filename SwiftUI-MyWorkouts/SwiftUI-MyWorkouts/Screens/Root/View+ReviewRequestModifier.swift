import SwiftUI

extension View {
    /// Подключает показ отложенного запроса оценки (на корне приложения).
    func reviewRequestHandling() -> some View {
        modifier(ReviewRequestModifier())
    }
}
