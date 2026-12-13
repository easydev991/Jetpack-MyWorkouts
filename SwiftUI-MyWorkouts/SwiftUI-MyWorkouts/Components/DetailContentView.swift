import SwiftUI

/// Общий скелет «по центру, без Card» для деталей записи и упражнения
/// (design D2, паритет `DetailContent.kt`): иконка (если известна),
/// название, значение, мета-строка и комментарий в тональном блоке.
/// Различия экранов — параметры: `headlineFontWeight` (`.semibold` —
/// запись) и `commentPadding` (16h/12v — упражнение, 12/12 — запись).
/// Цвет headline (`accentColor`) и стили остальных слотов (включая
/// мета-строку — дефолтный body, design D6) фиксированы внутри —
/// совпадают на обоих экранах. Пустой (после trim) или nil
/// комментарий — блок не рисуется (слот не резервируется).
struct DetailContentView: View {
    let iconNumber: Int?
    let title: String
    let headline: String
    var headlineFontWeight: Font.Weight?
    let meta: String
    let comment: String?
    var commentPadding = EdgeInsets(top: 16, leading: 12, bottom: 16, trailing: 12)

    /// Комментарий рисуется только при non-nil и не-whitespace (trim).
    private var showsComment: Bool {
        !(comment?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    var body: some View {
        VStack(spacing: 8) {
            ExerciseIconView(iconNumber: iconNumber)
            Text(title)
                .font(.title2)
                .multilineTextAlignment(.center)
            Text(headline)
                .font(.title)
                .fontWeight(headlineFontWeight)
                .foregroundStyle(Color.accentColor)
            Text(meta)
                .foregroundStyle(.secondary)
            if showsComment {
                Text(comment ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(commentPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(.horizontal, 24)
    }
}

#if DEBUG
#Preview("С комментарием") {
    DetailContentView(
        iconNumber: 13,
        title: "Подтягивания",
        headline: "3×12",
        meta: "Сегодня, 14:30",
        comment: "Хват сверху, без раскачки"
    )
}
#endif
