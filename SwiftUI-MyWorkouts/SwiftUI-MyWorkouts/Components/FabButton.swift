import SwiftUI

// MARK: - Общие элементы форм и FAB

/// FAB «+» (паритет FloatingActionButton): экшен и a11y-лейбл задаёт экран —
/// на каталоге лейбл зависит от активной вкладки (паритет ExercisesFab).
struct FabButton: View {
    let action: () -> Void
    let accessibilityLabel: String

    var body: some View {
        // Trailing-closure форма (не `Button(action: action)`): thunk превью
        // Xcode 27.2 падает «ambiguous use of '__designTimeSelection'» на
        // передаче closure-параметра как функции (тот же баг, что ломал
        // превью эталона Days на своих Button(action:)).
        Button {
            action()
        } label: {
            Image(systemName: "plus")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Color.accentColor))
                .accessibilityLabel(accessibilityLabel)
        }
        .padding(24)
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("FabButton") {
    FabButton(action: {}, accessibilityLabel: String(localized: "add_workout"))
        .environment(\.locale, Locale(identifier: "ru"))
}

#endif
