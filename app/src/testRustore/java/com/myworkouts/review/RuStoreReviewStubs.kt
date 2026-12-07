package com.myworkouts.review

import io.mockk.every
import io.mockk.mockk
import ru.rustore.sdk.core.exception.RuStoreException
import ru.rustore.sdk.core.tasks.Task
import ru.rustore.sdk.review.RuStoreReviewManager
import ru.rustore.sdk.review.model.ReviewInfo

/** Общий стаб фазы подготовки с ошибкой SDK для тестов review-флоу flavor `rustore`. */
internal fun stubRequestReviewFlowFails(
    manager: RuStoreReviewManager,
    sdkError: RuStoreException
) {
    val task: Task<ReviewInfo> = mockk()
    every { task.await() } throws sdkError
    every { manager.requestReviewFlow() } returns task
}
