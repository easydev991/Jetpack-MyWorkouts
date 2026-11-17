package com.myworkouts.data.db

/**
 * iOS-actual [PlatformContext]: маркерный тип — iOS API не требует
 * контекста, путь БД резолвится в actual-фабрике builder'а.
 *
 * Конструктор публичный (снято `private`, ios-convert tasks.md 2.1):
 * [IosPlatformContext] — единственный наследник, но экспорт класса в
 * SharedKit требует доступного конструктора для маркера.
 */
actual abstract class PlatformContext

/**
 * Публичный маркер-инстанс [PlatformContext] для composition root
 * SwiftUI-приложения (ios-convert tasks.md 2.1, design D2): iOS-фабрикам
 * БД/DataStore контекст не нужен, но сигнатуры
 * [WorkoutDatabaseFactory.create]/[createInMemory] требуют PlatformContext —
 * конструктор из Swift недоступен (abstract), поэтому единственный
 * готовый инстанс экспортируется ядром.
 */
object IosPlatformContext : PlatformContext()
