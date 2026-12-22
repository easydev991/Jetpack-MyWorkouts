import SwiftUI

/// Контент экрана «Данные приложения» без ViewModel (паритет
/// `AppDataScreenContent`): используется для превью в изоляции.
///
/// Вёрстка — системный паттерн экрана операций: центрированный плоский
/// стек кнопок `.borderedProminent` (интервал 16), порядок — экспорт →
/// восстановление → удаление; экспорт и удаление видны только при
/// наличии данных (появление/скрытие анимируется по `hasData`),
/// удаление — destructive-роль (красная заливка).
struct AppDataScreenContent: View {
    let hasData: Bool
    let isBusy: Bool
    let onExportClick: () -> Void
    let onRestoreClick: () -> Void
    let onDeleteClick: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            if hasData {
                Button(
                    String(localized: .createBackup),
                    action: onExportClick
                )
                .disabled(isBusy)
            }

            Button(
                String(localized: .restoreFromBackup),
                action: onRestoreClick
            )
            .disabled(isBusy)

            if hasData {
                Button(
                    String(localized: .deleteAllData),
                    role: .destructive,
                    action: onDeleteClick
                )
                .disabled(isBusy)
            }
        }
        .buttonStyle(.borderedProminent)
        .animation(.default, value: hasData)
        .navigationTitle(String(localized: .appData))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG

// MARK: - Превью (locale ru)

#Preview("Данные приложения") {
    NavigationStack {
        AppDataScreenContent(
            hasData: true,
            isBusy: false,
            onExportClick: {},
            onRestoreClick: {},
            onDeleteClick: {}
        )
    }
    .environment(\.locale, Locale(identifier: "ru"))
}

#endif
