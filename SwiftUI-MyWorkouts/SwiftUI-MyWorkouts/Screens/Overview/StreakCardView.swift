import SwiftUI

/// Градиент карточки серии (паритет StreakOrangeStart/StreakOrangeEnd).
private let streakOrangeStart = Color(red: 1, green: 0x57 / 255, blue: 0x22 / 255)
private let streakOrangeEnd = Color(red: 1, green: 0x98 / 255, blue: 0)

// MARK: - Карточка серии

/// Карточка серии: иконка огня слева, справа — «N дней подряд» крупно
/// и «Рекорд серии: N дней» мелко (показывается, только когда текущая
/// серия меньше рекордной). В Pending фон приглушается полупрозрачным
/// оранжевым, огонёк бледнее, текст — тёмный (паритет StreakCard).
struct StreakCardView: View {
    let streakDays: Int32
    let recordStreakDays: Int32
    let state: StreakCardState

    private var isPending: Bool {
        state == .pending
    }

    var body: some View {
        HStack(spacing: 14) {
            Text("🔥")
                .font(.system(size: 28))
                .opacity(isPending ? 0.3 : 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(isPending ? Color.secondary : Color.white)
                if streakDays < recordStreakDays {
                    Text(recordLabel)
                        .font(.footnote)
                        .foregroundStyle(isPending ? Color.secondary : Color.white.opacity(0.9))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: isPending
                    ? [streakOrangeStart.opacity(0.28), streakOrangeEnd.opacity(0.18)]
                    : [streakOrangeStart, streakOrangeEnd],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    /// Один день — «1 день», иначе — «N дней подряд» (паритет выбора
    /// plurals).
    private var title: String {
        let key = streakDays == 1 ? "overview_streak_days" : "overview_streak_days_in_a_row"
        return String.localizedStringWithFormat(
            String(localized: String.LocalizationValue(key)),
            streakDays
        )
    }

    private var recordLabel: String {
        let days = String(localized: .overviewStreakDays(Int(recordStreakDays)))
        return "\(String(localized: .overviewStreakRecord)) \(days)"
    }
}
