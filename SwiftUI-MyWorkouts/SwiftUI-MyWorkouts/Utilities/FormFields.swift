import SwiftUI

// MARK: - Общие элементы форм и FAB

/// Рамочное поле в стиле OutlinedTextField: подпись сверху, контент внутри
/// рамки (паритет M3-поля readOnly-дропдаунов) — общее для полей-дропдаунов
/// EntryCreate/ExerciseCreate (паритет ExerciseDropdownField и др.).
struct OutlinedFieldBox<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                content()
                Spacer(minLength: 8)
            }
            .padding(12)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
            )
        }
    }
}

/// FAB «+» (паритет FloatingActionButton): экшен и a11y-лейбл задаёт экран —
/// на каталоге лейбл зависит от активной вкладки (паритет ExercisesFab).
struct FabButton: View {
    let action: () -> Void
    let accessibilityLabel: String

    var body: some View {
        Button(action: action) {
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

// MARK: - Превью (светлая + тёмная, locale ru)

#Preview("OutlinedFieldBox — светлая") {
    OutlinedFieldBox(label: String(localized: "entry_field_exercise")) {
        Text(String(localized: "entry_hint_select_exercise"))
            .foregroundStyle(.secondary)
        Image(systemName: "chevron.up.chevron.down")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
    .padding(16)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("OutlinedFieldBox — тёмная") {
    OutlinedFieldBox(label: String(localized: "entry_field_exercise")) {
        Text(String(localized: "entry_hint_select_exercise"))
            .foregroundStyle(.secondary)
        Image(systemName: "chevron.up.chevron.down")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
    .padding(16)
    .environment(\.colorScheme, .dark)
    .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("FabButton — светлая") {
    FabButton(action: {}, accessibilityLabel: String(localized: "add_workout"))
        .environment(\.locale, Locale(identifier: "ru"))
}

#Preview("FabButton — тёмная") {
    FabButton(action: {}, accessibilityLabel: String(localized: "add_workout"))
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Locale(identifier: "ru"))
}
