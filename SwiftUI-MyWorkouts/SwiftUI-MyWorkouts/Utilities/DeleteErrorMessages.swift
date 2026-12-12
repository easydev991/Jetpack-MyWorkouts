import SharedKit

/// Вид ошибки удаления упражнения (паритет DeleteExerciseError; общий
/// для ExercisesScreen и ExerciseDetailScreen — раньше дублировался).
enum DeleteErrorKind: Equatable {
    case hasLinkedEntries
    case standardExercise
    case lastActive
    case other
}

/// Маппинг ошибки удаления упражнения в kind и локализованный текст
/// снекбара (паритет android `ui/util/DeleteErrorTexts.kt`).
enum DeleteErrorMessages {
    /// `nil`-ошибка → `nil` kind; неизвестный вариант ядра → `.other`
    /// (паритет else-ветки deleteErrorResId — снекбар не глотается).
    static func kind(for error: DeleteExerciseError?) -> DeleteErrorKind? {
        // Варианты sealed-класса импортируются вложенными типами
        // (swift_name «DeleteExerciseError.HasLinkedEntries»)
        if error is DeleteExerciseError.HasLinkedEntries {
            return .hasLinkedEntries
        }
        if error is DeleteExerciseError.StandardExercise {
            return .standardExercise
        }
        if error is DeleteExerciseError.LastActive {
            return .lastActive
        }
        if error is DeleteExerciseError.Other {
            return .other
        }
        return error == nil ? nil : .other
    }

    /// Локализованный текст ошибки (паритет deleteErrorText).
    static func message(for kind: DeleteErrorKind) -> String {
        switch kind {
        case .hasLinkedEntries:
            String(localized: .exerciseDeleteErrorUsedInWorkouts)
        case .standardExercise:
            String(localized: .exerciseDeleteErrorStandard)
        case .lastActive:
            String(localized: .exerciseLastActiveDeleteError)
        case .other:
            String(localized: .exerciseDeleteErrorGeneric)
        }
    }
}
