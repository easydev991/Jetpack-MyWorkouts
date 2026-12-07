package com.myworkouts.review

import com.myworkouts.domain.review.ReviewErrorType
import com.myworkouts.domain.review.ReviewFlowOutcome
import io.mockk.mockk
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import ru.rustore.sdk.core.exception.RuStoreApplicationBannedException
import ru.rustore.sdk.core.exception.RuStoreException
import ru.rustore.sdk.core.exception.RuStoreNotInstalledException
import ru.rustore.sdk.core.exception.RuStoreOutdatedException
import ru.rustore.sdk.core.exception.RuStoreUserBannedException
import ru.rustore.sdk.core.exception.RuStoreUserUnauthorizedException
import ru.rustore.sdk.review.RuStoreReviewManager
import ru.rustore.sdk.review.errors.RuStoreRequestLimitReached
import ru.rustore.sdk.review.errors.RuStoreReviewExists

/**
 * Чистый маппинг иерархии `RuStoreException` в доменный [ReviewErrorType]
 * (tasks 4.1, design D2): именованные подтипы → их константы, бан-ветки и
 * прочие неименованные подтипы → UNKNOWN (классификация сознательно не
 * шире шести значений). Сценарии двухфазного флоу — в
 * [RuStoreReviewFlowLauncherTest] (detekt `TooManyFunctions`).
 */
class RuStoreReviewOutcomeMappingTest {
    private val manager: RuStoreReviewManager = mockk()

    private fun launcher() = RuStoreReviewFlowLauncher(manager)

    /** Стабит падение фазы подготовки заданной ошибкой SDK. */
    private fun requestReviewFlowFails(sdkError: RuStoreException) = stubRequestReviewFlowFails(manager, sdkError)

    /** Прогон: фаза подготовки падает [sdkError], ожидается маппинг в [expected]. */
    private fun assertSdkMapped(
        sdkError: RuStoreException,
        expected: ReviewErrorType
    ) = runTest {
        // Given — подготовка данных падает ошибкой SDK
        requestReviewFlowFails(sdkError)

        // When
        val outcome = launcher().launch()

        // Then — ошибка возвращается значением исхода, а не выбросом
        assertEquals(ReviewFlowOutcome.Error(expected), outcome)
    }

    @Test
    fun not_installed_exception_maps_to_not_installed() =
        assertSdkMapped(RuStoreNotInstalledException(), ReviewErrorType.NOT_INSTALLED)

    @Test
    fun outdated_exception_maps_to_outdated() = assertSdkMapped(RuStoreOutdatedException(), ReviewErrorType.OUTDATED)

    @Test
    fun user_unauthorized_exception_maps_to_user_unauthorized() =
        assertSdkMapped(RuStoreUserUnauthorizedException(), ReviewErrorType.USER_UNAUTHORIZED)

    @Test
    fun request_limit_reached_maps_to_request_limit_reached() =
        assertSdkMapped(RuStoreRequestLimitReached(), ReviewErrorType.REQUEST_LIMIT_REACHED)

    @Test
    fun review_exists_maps_to_review_exists() = assertSdkMapped(RuStoreReviewExists(), ReviewErrorType.REVIEW_EXISTS)

    @Test
    fun application_banned_exception_maps_to_unknown() =
        assertSdkMapped(RuStoreApplicationBannedException(), ReviewErrorType.UNKNOWN)

    @Test
    fun user_banned_exception_maps_to_unknown() = assertSdkMapped(RuStoreUserBannedException(), ReviewErrorType.UNKNOWN)
}
