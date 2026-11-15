package com.myworkouts.data.db

import android.content.Context

/**
 * Android-actual [PlatformContext]: typealias на `android.content.Context` —
 * composition root (`MyWorkoutsApplication`) передаёт `Application` как есть,
 * без конверсии (design D3).
 */
actual typealias PlatformContext = Context
