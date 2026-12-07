package com.devamitkumartiwari.appcheck_kit

import com.devamitkumartiwari.appcheck_kit.generated.FlutterError

/** Error codes shared with Dart (`NativeErrorCodes` in platform_guard.dart). Keep in sync. */
internal object NativeErrors {
    const val NOT_FOUND = "NOT_FOUND"
    const val NOT_FROM_STORE = "NOT_FROM_STORE"
    const val STORE_UNAVAILABLE = "STORE_UNAVAILABLE"
    const val NO_ACTIVITY = "NO_ACTIVITY"
    const val UNSUPPORTED = "UNSUPPORTED"
    const val PERMISSION = "PERMISSION"
    const val INVALID_ARGUMENT = "INVALID_ARGUMENT"

    fun error(code: String, message: String, details: Any? = null) = FlutterError(code, message, details)
}
