package com.devamitkumartiwari.appcheck_kit

import android.app.Activity
import android.content.Context
import com.devamitkumartiwari.appcheck_kit.generated.AppGalleryUpdateMsg

/**
 * Used when Huawei support is off (the default). Switch it on with
 * `appcheck_kit.huawei=true` in the app's `android/gradle.properties`.
 */
@Suppress("UNUSED_PARAMETER")
internal class AppGalleryUpdates(context: Context) {
    var activity: Activity? = null

    fun isAvailable(): Boolean = false

    suspend fun checkForUpdate(): AppGalleryUpdateMsg = throw off()

    fun showUpdateDialog(requireUpdate: Boolean): Boolean = throw off()

    private fun off() = NativeErrors.error(
        NativeErrors.NOT_FROM_STORE,
        "Huawei support is off. Add appcheck_kit.huawei=true to android/gradle.properties",
    )
}
