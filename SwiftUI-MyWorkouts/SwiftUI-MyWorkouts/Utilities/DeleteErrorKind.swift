/// Вид ошибки удаления упражнения (паритет DeleteExerciseError; общий
/// для ExercisesScreen и ExerciseDetailScreen — раньше дублировался).
enum DeleteErrorKind: Equatable {
    case hasLinkedEntries
    case standardExercise
    case lastActive
    case other
}
