package com.devamitkumartiwari.app_check

import android.app.Activity
import android.content.Context
import com.devamitkumartiwari.app_check.generated.AppGalleryUpdateMsg

/**
 * Used when Huawei support is off (the default). Switch it on with
 * `app_check.huawei=true` in the app's `android/gradle.properties`.
 */
@Suppress("UNUSED_PARAMETER")
internal class AppGalleryUpdates(context: Context) {
    var activity: Activity? = null

    fun isAvailable(): Boolean = false

    suspend fun checkForUpdate(): AppGalleryUpdateMsg = throw off()

    fun showUpdateDialog(requireUpdate: Boolean): Boolean = throw off()

    private fun off() = NativeErrors.error(
        NativeErrors.NOT_FROM_STORE,
        "Huawei support is off. Add app_check.huawei=true to android/gradle.properties",
    )
}
