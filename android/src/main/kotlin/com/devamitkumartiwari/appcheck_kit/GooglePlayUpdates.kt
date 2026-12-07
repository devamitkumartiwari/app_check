package com.devamitkumartiwari.appcheck_kit

import android.app.Activity
import android.content.Context
import android.content.Intent
import com.devamitkumartiwari.appcheck_kit.generated.PlaySimulationMsg
import com.devamitkumartiwari.appcheck_kit.generated.PlayDownloadMsg
import com.devamitkumartiwari.appcheck_kit.generated.PigeonEventSink
import com.devamitkumartiwari.appcheck_kit.generated.PlayUpdateMsg
import com.devamitkumartiwari.appcheck_kit.generated.PlayFlowResultMsg
import com.google.android.gms.tasks.Task
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.appupdate.testing.FakeAppUpdateManager
import com.google.android.play.core.install.InstallException
import com.google.android.play.core.install.InstallState
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.ActivityResult
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallErrorCode
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Google Play updates: update now (full screen) or download in the background,
 * plus a debug-only simulation on [FakeAppUpdateManager] that runs the whole flow
 * without a Play install.
 */
internal class GooglePlayUpdates(private val context: Context) {
    private var realManager: AppUpdateManager? = null
    private var fakeManager: FakeAppUpdateManager? = null
    private var simulation: PlaySimulationMsg? = null

    var activity: Activity? = null
    private var sink: PigeonEventSink<PlayDownloadMsg>? = null
    private var pendingResult: CompletableDeferred<PlayFlowResultMsg>? = null
    private var lastFlowType: Int? = null

    private val manager: AppUpdateManager
        get() = fakeManager ?: realManager ?: AppUpdateManagerFactory.create(context).also { realManager = it }

    private val listener = InstallStateUpdatedListener { state -> emit(state) }
    private var listenerRegistered = false

    // ---------------------------------------------------------------- checks

    suspend fun checkForUpdate(): PlayUpdateMsg = toMessage(manager.appUpdateInfo.await())

    suspend fun updateNow(): PlayFlowResultMsg = startFlow(AppUpdateType.IMMEDIATE)

    suspend fun downloadInBackground(): PlayFlowResultMsg {
        ensureListener()
        return startFlow(AppUpdateType.FLEXIBLE)
    }

    suspend fun installDownloaded() {
        val fake = fakeManager
        if (fake != null) {
            fake.completeUpdate()
            if (simulation?.downloadFails == true) fake.installFails() else fake.installCompletes()
            return
        }
        manager.completeUpdate().await()
    }

    fun simulate(config: PlaySimulationMsg?) {
        removeListener()
        simulation = config
        fakeManager = config?.let { c ->
            FakeAppUpdateManager(context).apply {
                setUpdateAvailable(c.availableVersionCode.toInt())
                setUpdatePriority(c.priority.toInt())
                c.daysSinceRelease?.let { setClientVersionStalenessDays(it.toInt()) }
            }
        }
    }

    // ------------------------------------------------------------ event sink

    fun attachSink(eventSink: PigeonEventSink<PlayDownloadMsg>) {
        sink = eventSink
        ensureListener()
    }

    fun detachSink() {
        sink = null
        removeListener()
    }

    // ------------------------------------------------------- activity hooks

    /** Called from the plugin's ActivityResultListener. */
    fun onActivityResult(requestCode: Int, resultCode: Int, @Suppress("UNUSED_PARAMETER") data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = when (resultCode) {
            Activity.RESULT_OK -> PlayFlowResultMsg.ACCEPTED
            Activity.RESULT_CANCELED -> PlayFlowResultMsg.DECLINED
            ActivityResult.RESULT_IN_APP_UPDATE_FAILED -> PlayFlowResultMsg.FAILED
            else -> PlayFlowResultMsg.FAILED
        }
        pendingResult?.complete(result)
        pendingResult = null
        return true
    }

    /**
     * Resumes an update-now flow the user left: Play requires the full-screen
     * flow to be shown again when the app returns to the foreground.
     */
    fun onActivityResumed() {
        if (lastFlowType != AppUpdateType.IMMEDIATE) return
        val current = activity ?: return
        manager.appUpdateInfo.addOnSuccessListener { info ->
            if (info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS) {
                runCatching {
                    manager.startUpdateFlowForResult(info, current, AppUpdateOptions.defaultOptions(AppUpdateType.IMMEDIATE), REQUEST_CODE)
                }
            }
        }
    }

    fun dispose() {
        removeListener()
        pendingResult?.complete(PlayFlowResultMsg.FAILED)
        pendingResult = null
    }

    // -------------------------------------------------------------- private

    private suspend fun startFlow(type: Int): PlayFlowResultMsg {
        val current = activity ?: throw NativeErrors.error(NativeErrors.NO_ACTIVITY, "No foreground activity to show the Play update flow")
        val info = manager.appUpdateInfo.await()
        val available = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE ||
            info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS
        if (!available) throw NativeErrors.error(NativeErrors.NOT_FOUND, "No update available on Google Play")
        if (!info.isUpdateTypeAllowed(type)) {
            throw NativeErrors.error(NativeErrors.UNSUPPORTED, "Update type $type is not allowed for this update")
        }

        val fake = fakeManager
        lastFlowType = type
        if (fake != null) return runSimulation(fake, info, current, type)

        pendingResult?.complete(PlayFlowResultMsg.FAILED)
        val deferred = CompletableDeferred<PlayFlowResultMsg>()
        pendingResult = deferred
        val started = try {
            manager.startUpdateFlowForResult(info, current, AppUpdateOptions.defaultOptions(type), REQUEST_CODE)
        } catch (e: Exception) {
            pendingResult = null
            throw NativeErrors.error(NativeErrors.UNSUPPORTED, "Could not start the Play update flow: ${e.message}")
        }
        if (!started) {
            pendingResult = null
            return PlayFlowResultMsg.FAILED
        }
        return deferred.await()
    }

    /** Plays the user's part on the test manager so the flow completes on its own. */
    private fun runSimulation(fake: FakeAppUpdateManager, info: AppUpdateInfo, activity: Activity, type: Int): PlayFlowResultMsg {
        val config = simulation
        fake.startUpdateFlowForResult(info, activity, AppUpdateOptions.defaultOptions(type), REQUEST_CODE)
        if (config?.userDeclines == true) {
            fake.userRejectsUpdate()
            return PlayFlowResultMsg.DECLINED
        }
        fake.userAcceptsUpdate()
        fake.setTotalBytesToDownload(FAKE_TOTAL_BYTES)
        fake.downloadStarts()
        fake.setBytesDownloaded(FAKE_TOTAL_BYTES / 2)
        if (config?.downloadFails == true) {
            fake.downloadFails()
            return PlayFlowResultMsg.FAILED
        }
        fake.setBytesDownloaded(FAKE_TOTAL_BYTES)
        fake.downloadCompletes()
        if (type == AppUpdateType.IMMEDIATE) {
            fake.completeUpdate()
            fake.installCompletes()
        }
        return PlayFlowResultMsg.ACCEPTED
    }

    private fun ensureListener() {
        if (!listenerRegistered) {
            manager.registerListener(listener)
            listenerRegistered = true
        }
    }

    private fun removeListener() {
        if (listenerRegistered) {
            runCatching { manager.unregisterListener(listener) }
            listenerRegistered = false
        }
    }

    private fun emit(state: InstallState) {
        sink?.success(
            PlayDownloadMsg(
                stage = state.installStatus().toLong(),
                bytesDownloaded = state.bytesDownloaded(),
                totalBytes = state.totalBytesToDownload(),
                errorCode = state.installErrorCode().toLong(),
            ),
        )
        if (state.installStatus() == InstallStatus.INSTALLED || state.installStatus() == InstallStatus.FAILED ||
            state.installStatus() == InstallStatus.CANCELED
        ) {
            lastFlowType = null
        }
    }

    companion object {
        const val REQUEST_CODE = 0x41C7
        private const val FAKE_TOTAL_BYTES = 20L * 1024 * 1024

        fun toMessage(info: AppUpdateInfo): PlayUpdateMsg {
            val now = AppUpdateOptions.defaultOptions(AppUpdateType.IMMEDIATE)
            val background = AppUpdateOptions.defaultOptions(AppUpdateType.FLEXIBLE)
            return PlayUpdateMsg(
                availability = info.updateAvailability().toLong(),
                canUpdateNow = info.isUpdateTypeAllowed(now),
                updateNowBlockers = info.getFailedUpdatePreconditions(now).map { it.toLong() },
                canDownloadInBackground = info.isUpdateTypeAllowed(background),
                backgroundDownloadBlockers = info.getFailedUpdatePreconditions(background).map { it.toLong() },
                availableVersionCode = info.availableVersionCode().toLong(),
                downloadStage = info.installStatus().toLong(),
                packageName = info.packageName(),
                daysSinceRelease = info.clientVersionStalenessDays()?.toLong(),
                priority = info.updatePriority().toLong(),
                bytesDownloaded = info.bytesDownloaded(),
                totalBytes = info.totalBytesToDownload(),
            )
        }

        /** Maps Play errors to the shared codes; ERROR_API_NOT_AVAILABLE = not installed from Play. */
        fun mapException(e: Throwable): Throwable {
            if (e !is InstallException) return e
            val code = when (e.errorCode) {
                InstallErrorCode.ERROR_API_NOT_AVAILABLE, InstallErrorCode.ERROR_APP_NOT_OWNED -> NativeErrors.NOT_FROM_STORE
                InstallErrorCode.ERROR_PLAY_STORE_NOT_FOUND -> NativeErrors.STORE_UNAVAILABLE
                else -> "PLAY_ERROR_${e.errorCode}"
            }
            return NativeErrors.error(code, e.message ?: "Play error ${e.errorCode}", e.errorCode)
        }
    }
}

/** Awaits a Play Services task, translating Play errors. */
internal suspend fun <T> Task<T>.await(): T = suspendCancellableCoroutine { cont ->
    addOnSuccessListener { cont.resume(it) }
    addOnFailureListener { cont.resumeWithException(GooglePlayUpdates.mapException(it)) }
}
