package com.devamitkumartiwari.appcheck_kit

import android.app.Activity
import android.content.Context
import android.content.Intent
import com.devamitkumartiwari.appcheck_kit.generated.AppGalleryUpdateMsg
import com.huawei.hms.api.ConnectionResult
import com.huawei.hms.api.HuaweiApiAvailability
import com.huawei.hms.jos.AppParams
import com.huawei.hms.jos.JosApps
import com.huawei.updatesdk.service.appmgr.bean.ApkUpgradeInfo
import com.huawei.updatesdk.service.otaupdate.CheckUpdateCallBack
import com.huawei.updatesdk.service.otaupdate.UpdateKey
import kotlinx.coroutines.suspendCancellableCoroutine
import java.io.Serializable
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume

/**
 * Huawei AppGallery updates through HMS Core (`com.huawei.hms:appservice`).
 *
 * Compiled only when the app sets `appcheck_kit.huawei=true` in `android/gradle.properties`;
 * otherwise the stub in `src/nohuawei` is used and no HMS SDK is bundled.
 */
internal class AppGalleryUpdates(private val context: Context) {
    var activity: Activity? = null
    private var initialisedFor: Activity? = null
    private var lastRelease: ApkUpgradeInfo? = null

    fun isAvailable(): Boolean = try {
        HuaweiApiAvailability.getInstance().isHuaweiMobileServicesAvailable(context) == ConnectionResult.SUCCESS
    } catch (e: Throwable) {
        false
    }

    suspend fun checkForUpdate(): AppGalleryUpdateMsg {
        if (!isAvailable()) throw NativeErrors.error(NativeErrors.NOT_FROM_STORE, "HMS Core is not available on this device")
        val current = requireActivity()
        ensureInit(current)
        return suspendCancellableCoroutine { cont ->
            val done = AtomicBoolean(false)
            fun finish(msg: AppGalleryUpdateMsg) {
                if (done.compareAndSet(false, true) && cont.isActive) cont.resume(msg)
            }
            JosApps.getAppUpdateClient(current).checkAppUpdate(
                current,
                object : CheckUpdateCallBack {
                    override fun onUpdateInfo(intent: Intent?) = finish(read(intent))

                    override fun onMarketInstallInfo(intent: Intent?) {}

                    override fun onMarketStoreError(responseCode: Int) =
                        finish(AppGalleryUpdateMsg(status = responseCode.toLong(), failReason = "AppGallery error $responseCode"))

                    override fun onUpdateStoreError(responseCode: Int) =
                        finish(AppGalleryUpdateMsg(status = responseCode.toLong(), failReason = "Update service error $responseCode"))
                },
            )
        }
    }

    fun showUpdateDialog(requireUpdate: Boolean): Boolean {
        val release = lastRelease ?: return false
        val current = requireActivity()
        JosApps.getAppUpdateClient(current).showUpdateDialog(current, release, requireUpdate)
        return true
    }

    private fun requireActivity(): Activity =
        activity ?: throw NativeErrors.error(NativeErrors.NO_ACTIVITY, "No foreground activity for the AppGallery check")

    /** HMS needs JosAppsClient.init() once before other calls. */
    private fun ensureInit(current: Activity) {
        if (initialisedFor === current) return
        runCatching { JosApps.getJosAppsClient(current).init(AppParams()) }
        initialisedFor = current
    }

    private fun read(intent: Intent?): AppGalleryUpdateMsg {
        if (intent == null) return AppGalleryUpdateMsg(status = STATUS_UNKNOWN, failReason = "Empty update response")
        val status = intent.getIntExtra(UpdateKey.STATUS, STATUS_UNKNOWN.toInt()).toLong()
        val failReason = intent.getStringExtra(UpdateKey.FAIL_REASON)
        @Suppress("DEPRECATION")
        val info: Serializable? = intent.getSerializableExtra(UpdateKey.INFO)
        if (info !is ApkUpgradeInfo) {
            lastRelease = null
            return AppGalleryUpdateMsg(status = status, failReason = failReason)
        }
        lastRelease = info
        return AppGalleryUpdateMsg(
            status = status,
            versionName = info.getVersion_(),
            versionCode = info.getVersionCode_().toLong(),
            releaseNotes = info.getNewFeatures_(),
            isRequired = info.getIsCompulsoryUpdate_() == 1,
            failReason = failReason,
        )
    }

    private companion object {
        const val STATUS_UNKNOWN = -99L
    }
}
