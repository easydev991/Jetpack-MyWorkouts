import SwiftUI

extension View {
    /// Подключает перехват закрытия экрана с несохранёнными изменениями.
    func unsavedChangesGuard(hasChanges: Bool, onClose: @escaping () -> Void) -> some View {
        modifier(UnsavedChangesGuard(hasChanges: hasChanges, onClose: onClose))
    }
}
