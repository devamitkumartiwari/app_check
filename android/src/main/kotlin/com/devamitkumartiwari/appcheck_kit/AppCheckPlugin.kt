package com.devamitkumartiwari.appcheck_kit

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Bundle
import com.devamitkumartiwari.appcheck_kit.generated.AppCheckHostApi
import com.devamitkumartiwari.appcheck_kit.generated.AppGalleryUpdateMsg
import com.devamitkumartiwari.appcheck_kit.generated.AppInfoMsg
import com.devamitkumartiwari.appcheck_kit.generated.InstallOriginMsg
import com.devamitkumartiwari.appcheck_kit.generated.DeviceAppMsg
import com.devamitkumartiwari.appcheck_kit.generated.PigeonEventSink
import com.devamitkumartiwari.appcheck_kit.generated.PlayDownloadMsg
import com.devamitkumartiwari.appcheck_kit.generated.PlayDownloadsStreamHandler
import com.devamitkumartiwari.appcheck_kit.generated.PlayFlowResultMsg
import com.devamitkumartiwari.appcheck_kit.generated.PlaySimulationMsg
import com.devamitkumartiwari.appcheck_kit.generated.PlayUpdateMsg
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** appcheck_kit Android entry point. Work is delegated to [DeviceAppsReader], [GooglePlayUpdates] and [AppGalleryUpdates]. */
class AppCheckPlugin : FlutterPlugin, ActivityAware, AppCheckHostApi, PluginRegistry.ActivityResultListener {
    private lateinit var context: Context
    private lateinit var reader: DeviceAppsReader
    private lateinit var play: GooglePlayUpdates
    private lateinit var appGallery: AppGalleryUpdates
    private var binding: ActivityPluginBinding? = null
    private var lifecycleCallbacks: Application.ActivityLifecycleCallbacks? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        reader = DeviceAppsReader(context)
        play = GooglePlayUpdates(context)
        appGallery = AppGalleryUpdates(context)
        AppCheckHostApi.setUp(flutterPluginBinding.binaryMessenger, this)
        PlayDownloadsStreamHandler.register(
            flutterPluginBinding.binaryMessenger,
            object : PlayDownloadsStreamHandler() {
                override fun onListen(p0: Any?, sink: PigeonEventSink<PlayDownloadMsg>) {
                    play.attachSink(sink)
                }

                override fun onCancel(p0: Any?) {
                    play.detachSink()
                }
            },
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        AppCheckHostApi.setUp(binding.binaryMessenger, null)
        play.dispose()
    }

    // ------------------------------------------------------------- activity

    override fun onAttachedToActivity(binding: ActivityPluginBinding) = attach(binding)

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = attach(binding)

    override fun onDetachedFromActivityForConfigChanges() = detach()

    override fun onDetachedFromActivity() = detach()

    private fun attach(b: ActivityPluginBinding) {
        binding = b
        play.activity = b.activity
        appGallery.activity = b.activity
        b.addActivityResultListener(this)
        val callbacks = object : SimpleActivityLifecycleCallbacks() {
            override fun onActivityResumed(activity: Activity) {
                if (activity === b.activity) play.onActivityResumed()
            }
        }
        b.activity.application.registerActivityLifecycleCallbacks(callbacks)
        lifecycleCallbacks = callbacks
    }

    private fun detach() {
        binding?.let { b ->
            b.removeActivityResultListener(this)
            lifecycleCallbacks?.let { b.activity.application.unregisterActivityLifecycleCallbacks(it) }
        }
        lifecycleCallbacks = null
        binding = null
        play.activity = null
        appGallery.activity = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean =
        play.onActivityResult(requestCode, resultCode, data)

    // -------------------------------------------------------------- host API

    override fun readAppInfo(): AppInfoMsg = reader.appInfo()

    override fun readInstallOrigin(): InstallOriginMsg = reader.installOrigin()

    override fun findApp(id: String): DeviceAppMsg? = reader.find(id)

    override suspend fun listApps(withIcons: Boolean, includeSystemApps: Boolean): List<DeviceAppMsg> =
        withContext(Dispatchers.IO) { reader.listApps(withIcons, includeSystemApps) }

    override suspend fun openApp(id: String): Boolean = reader.open(id)

    override suspend fun openUrl(url: String): Boolean = reader.openUrl(url)

    /** iOS-only concept (LSApplicationQueriesSchemes); Android uses <queries>. */
    override fun declaredUrlSchemes(): List<String> = emptyList()

    override suspend fun playCheckForUpdate(): PlayUpdateMsg = play.checkForUpdate()

    override suspend fun playUpdateNow(): PlayFlowResultMsg = play.updateNow()

    override suspend fun playDownloadInBackground(): PlayFlowResultMsg = play.downloadInBackground()

    override suspend fun playInstallDownloaded() = play.installDownloaded()

    override fun playSimulate(simulation: PlaySimulationMsg?) {
        val debuggable = (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (simulation != null && !debuggable) {
            throw NativeErrors.error(NativeErrors.UNSUPPORTED, "Play update simulation is only available in debug builds")
        }
        play.simulate(simulation)
    }

    override fun appGalleryIsAvailable(): Boolean = appGallery.isAvailable()

    override suspend fun appGalleryCheckForUpdate(): AppGalleryUpdateMsg = appGallery.checkForUpdate()

    override suspend fun appGalleryShowUpdateDialog(requireUpdate: Boolean): Boolean =
        appGallery.showUpdateDialog(requireUpdate)
}

/** No-op base so only the needed callback is overridden. */
internal abstract class SimpleActivityLifecycleCallbacks : Application.ActivityLifecycleCallbacks {
    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
    override fun onActivityStarted(activity: Activity) {}
    override fun onActivityResumed(activity: Activity) {}
    override fun onActivityPaused(activity: Activity) {}
    override fun onActivityStopped(activity: Activity) {}
    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
    override fun onActivityDestroyed(activity: Activity) {}
}
