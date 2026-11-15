package com.myworkouts.data.repository

import androidx.sqlite.SQLiteException

/**
 * Дискриминатор constraint-нарушений внутри общего catch [SQLiteException]
 * (design D6, спайк 1.2): generic SQLite-сбой (диск, повреждение БД) и
 * нарушение FK/unique различаются платформенно. androidMain — тип-чек
 * `android.database.sqlite.SQLiteConstraintException` (androidx.sqlite 2.5+
 * на android — typealias framework-иерархии; рантайм-кейс верифицирован
 * спайком задачи 1.2, design D2), iosMain — message-чек «constraint» в тексте
 * нативного SQLite («UNIQUE constraint failed» и т.п.).
 */
internal expect fun isConstraintViolation(exception: SQLiteException): Boolean
