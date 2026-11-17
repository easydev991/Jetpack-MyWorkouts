/// In-memory holder сессии процесса (паритет
/// app/src/main/java/com/myworkouts/ui/review/ReviewSessionHolder.kt):
/// единственный флаг «авто-запрос оценки приложения в этой сессии уже
/// выполнялся». Пишется при запуске авто-флоу — флаг закрывается ДО
/// запуска лаунчера (паритет MainViewModel.runReviewFlow), читается при
/// планировании после создания записи (паритет
/// EntryCreateViewModel.planReviewMilestone).
///
/// Не персистится: смерть процесса — новая сессия (флаг сбрасывается
/// фактом пересоздания process-singleton'а в AppDependencies). Метода
/// reset нет: сброс счётчиков при полном удалении данных
/// (ReviewCountersDataStore.reset) флаг сессии не трогает (design D2/D3).
final class ReviewSessionHolder {
    /// true — авто-запрос в этой сессии уже выполнялся, повторный в той
    /// же сессии не инициируется.
    var hasAutoRequestRun = false
}
