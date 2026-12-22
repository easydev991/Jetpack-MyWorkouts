// MARK: - Состояние карточки серии (паритет StreakCardState.kt)

/// Режим отображения карточки серии во вкладке «Активность» (паритет
/// StreakCardState.kt): `active` — стрик идёт (тренировка сегодня),
/// `pending` — вчера была тренировка, сегодня ещё не продлили, `lost` —
/// день без тренировки уже прошёл, стрик сломан.
enum StreakCardState {
    case active
    case pending
    case lost
}
