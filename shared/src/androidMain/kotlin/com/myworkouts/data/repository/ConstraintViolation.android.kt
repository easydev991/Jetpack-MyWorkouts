package com.myworkouts.data.repository

import android.database.sqlite.SQLiteConstraintException
import androidx.sqlite.SQLiteException

/** Тип-чек framework-класса: на android androidx.sqlite — typealias его иерархии (спайк 1.2). */
internal actual fun isConstraintViolation(exception: SQLiteException): Boolean = exception is SQLiteConstraintException
