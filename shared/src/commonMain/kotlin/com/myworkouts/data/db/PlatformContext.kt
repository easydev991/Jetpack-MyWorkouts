package com.myworkouts.data.db

/**
 * Платформенно-нейтральный контекст для KMP-фабрик БД (design D3):
 * androidMain — actual typealias на `android.content.Context`
 * (composition root передаёт `Application` без конверсии), iosMain —
 * маркерный тип. Глобального контекст-холдера в проекте нет — manual DI
 * доставляет контекст явно.
 */
expect abstract class PlatformContext
