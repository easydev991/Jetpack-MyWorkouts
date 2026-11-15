package com.myworkouts.data.repository

import androidx.sqlite.SQLiteException

/** Message-чек: нативный SQLite помечает FK/unique-сбои словом «constraint». */
internal actual fun isConstraintViolation(exception: SQLiteException): Boolean =
    "constraint" in exception.message.orEmpty()
