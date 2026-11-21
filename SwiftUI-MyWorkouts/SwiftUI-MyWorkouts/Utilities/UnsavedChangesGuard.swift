import SwiftUI

// MARK: - Перехват закрытия с несохранёнными изменениями

/// Единый перехват закрытия экранов форм (EntryCreate/ExerciseCreate/
/// CategoryCreate, паритет BackHandler Android): при несохранённых
/// изменениях системная back-кнопка скрывается (динамический
/// `navigationBarBackButtonHidden` — поп-жест тоже отключается, поэтому
/// в тулбаре появляется кастомная стрелка с подтверждением закрытия,
/// design Decision 3); без изменений — системный back работает как есть.
struct UnsavedChangesGuard: ViewModifier {
    /// «Есть что терять»: показ стрелки/диалога.
    let hasChanges: Bool

    /// Фактический выход с экрана (навигация назад).
    let onClose: () -> Void

    @State private var showConfirmDialog = false

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(hasChanges)
            .toolbar {
                if hasChanges {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            attemptClose()
                        } label: {
                            Image(systemName: "chevron.backward")
                                .accessibilityLabel(String(localized: "back"))
                        }
                    }
                }
            }
            .alert(
                String(localized: "entry_confirm_close_dialog_title"),
                isPresented: $showConfirmDialog
            ) {
                Button(String(localized: "entry_confirm_close"), role: .destructive) {
                    showConfirmDialog = false
                    onClose()
                }
                Button(String(localized: "cancel"), role: .cancel) {
                    showConfirmDialog = false
                }
            } message: {
                Text(String(localized: "entry_confirm_close_dialog_message"))
            }
    }

    /// Единая точка закрытия (стрелка и подтверждение back): при
    /// несохранённых изменениях — диалог, иначе выход.
    private func attemptClose() {
        if hasChanges {
            showConfirmDialog = true
        } else {
            onClose()
        }
    }
}

extension View {
    /// Подключает перехват закрытия экрана с несохранёнными изменениями.
    func unsavedChangesGuard(hasChanges: Bool, onClose: @escaping () -> Void) -> some View {
        modifier(UnsavedChangesGuard(hasChanges: hasChanges, onClose: onClose))
    }
}
