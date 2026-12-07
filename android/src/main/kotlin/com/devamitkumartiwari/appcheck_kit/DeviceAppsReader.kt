package com.devamitkumartiwari.appcheck_kit

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import com.devamitkumartiwari.appcheck_kit.generated.InstallOriginMsg
import com.devamitkumartiwari.appcheck_kit.generated.DeviceAppMsg
import com.devamitkumartiwari.appcheck_kit.generated.AppInfoMsg
import java.io.ByteArrayOutputStream

/**
 * Package-manager queries. Every API-level branch is isolated in a helper so the
 * minSdk 24 floor and the API 30 / 33 behaviour changes are explicit and testable.
 */
internal class DeviceAppsReader(private val context: Context) {
    private val pm: PackageManager get() = context.packageManager

    fun appInfo(): AppInfoMsg {
        val info = packageInfoOrNull(context.packageName)
            ?: throw NativeErrors.error(NativeErrors.NOT_FOUND, "Own package not found")
        return AppInfoMsg(
            appId = context.packageName,
            appName = info.applicationInfo?.loadLabel(pm)?.toString() ?: context.packageName,
            version = info.versionName ?: "",
            buildNumber = versionCodeOf(info).toString(),
            osVersion = Build.VERSION.RELEASE ?: Build.VERSION.SDK_INT.toString(),
            installedAtMs = info.firstInstallTime,
            updatedAtMs = info.lastUpdateTime,
        )
    }

    fun installOrigin(): InstallOriginMsg = installOriginOf(context.packageName)

    fun installOriginOf(packageName: String): InstallOriginMsg {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val source = pm.getInstallSourceInfo(packageName)
                InstallOriginMsg(
                    installerPackage = source.installingPackageName,
                    initiatingPackage = source.initiatingPackageName,
                )
            } else {
                @Suppress("DEPRECATION")
                InstallOriginMsg(installerPackage = pm.getInstallerPackageName(packageName))
            }
        } catch (e: PackageManager.NameNotFoundException) {
            InstallOriginMsg()
        } catch (e: IllegalArgumentException) {
            InstallOriginMsg()
        }
    }

    /** Null when not installed or not visible (Android 11+ needs `<queries>`). */
    fun find(packageName: String): DeviceAppMsg? {
        val info = packageInfoOrNull(packageName) ?: return null
        return toMessage(info, withIcon = false)
    }

    fun listApps(withIcons: Boolean, includeSystemApps: Boolean): List<DeviceAppMsg> {
        val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getInstalledPackages(0)
        }
        return packages
            .filter { includeSystemApps || !isSystem(it.applicationInfo) }
            .map { toMessage(it, withIcons) }
    }

    /** Opens by package name, falling back to treating [id] as a URL / scheme. */
    fun open(id: String): Boolean {
        val launchIntent = if (id.contains("://") || id.endsWith(":")) null else pm.getLaunchIntentForPackage(id)
        if (launchIntent != null) {
            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            return start(launchIntent)
        }
        return if (id.contains(":")) openUrl(id) else false
    }

    fun openUrl(url: String): Boolean {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return start(intent)
    }

    private fun start(intent: Intent): Boolean = try {
        context.startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    }

    private fun packageInfoOrNull(packageName: String): PackageInfo? = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(packageName, 0)
        }
    } catch (e: PackageManager.NameNotFoundException) {
        null
    }

    private fun toMessage(info: PackageInfo, withIcon: Boolean): DeviceAppMsg {
        val app = info.applicationInfo
        return DeviceAppMsg(
            id = info.packageName,
            name = app?.loadLabel(pm)?.toString(),
            versionName = info.versionName,
            versionCode = versionCodeOf(info),
            isSystemApp = isSystem(app),
            isEnabled = app?.enabled,
            icon = if (withIcon && app != null) iconBytes(app) else null,
            installerPackage = installOriginOf(info.packageName).installerPackage,
            installedAtMs = info.firstInstallTime,
            updatedAtMs = info.lastUpdateTime,
            targetSdk = app?.targetSdkVersion?.toLong(),
        )
    }

    private fun iconBytes(app: ApplicationInfo): ByteArray? = try {
        val bitmap = drawableToBitmap(app.loadIcon(pm))
        ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    } catch (e: Exception) {
        null
    }

    companion object {
        fun versionCodeOf(info: PackageInfo): Long =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }

        fun isSystem(app: ApplicationInfo?): Boolean =
            app != null && (app.flags and (ApplicationInfo.FLAG_SYSTEM or ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0

        private fun drawableToBitmap(drawable: Drawable): Bitmap {
            if (drawable is BitmapDrawable && drawable.bitmap != null) return drawable.bitmap
            val width = drawable.intrinsicWidth.takeIf { it > 0 } ?: 96
            val height = drawable.intrinsicHeight.takeIf { it > 0 } ?: 96
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            return bitmap
        }
    }
}
