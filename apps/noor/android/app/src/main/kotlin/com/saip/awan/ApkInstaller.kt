package com.saip.awan

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.StatFs
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

/**
 * Validates a downloaded APK against the installed application and submits it
 * to Android PackageInstaller. User confirmation is always handled by Android.
 */
class ApkInstaller(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL).apply {
        setMethodCallHandler(this@ApkInstaller)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canInstall" -> result.success(canInstall())
            "installedApkPath" -> result.success(context.applicationInfo?.sourceDir)
            "primaryAbi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
            "availableStorageBytes" -> {
                try {
                    val stats = StatFs(context.cacheDir.absolutePath)
                    result.success(stats.availableBytes)
                } catch (_: Exception) {
                    result.success(null)
                }
            }
            "installedAppInfo" -> {
                try {
                    val info = installedPackageInfo()
                    result.success(
                        mapOf(
                            "applicationId" to context.packageName,
                            "versionCode" to packageVersionCode(info),
                            "versionName" to (info.versionName ?: ""),
                        )
                    )
                } catch (e: Exception) {
                    result.error("package_info_failed", "Installed app information is unavailable.", null)
                }
            }
            "validateApk" -> {
                val path = call.argument<String>("path")
                val expectedPackageId = call.argument<String>("expectedPackageId")
                val expectedVersionCode = call.argument<Number>("expectedVersionCode")?.toLong()
                if (path.isNullOrBlank() || expectedPackageId.isNullOrBlank() || expectedVersionCode == null) {
                    result.error("bad_args", "APK validation arguments are incomplete.", null)
                    return
                }
                try {
                    validateApk(File(path), expectedPackageId, expectedVersionCode)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("apk_validation_failed", e.message ?: "APK validation failed.", null)
                }
            }
            "install" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrBlank()) {
                    result.error("bad_args", "path is required", null)
                    return
                }
                try {
                    if (!canInstall()) {
                        result.error("install_permission_required", "Allow app installation in Android settings.", null)
                        return
                    }
                    submitInstallSession(File(path))
                    result.success(true)
                } catch (e: Exception) {
                    result.error("install_failed", "Android could not start the installation.", null)
                }
            }
            "openInstallSettings" -> {
                try {
                    openUnknownSourcesSettings()
                    result.success(true)
                } catch (e: Exception) {
                    result.error("settings_unavailable", "Installation settings are unavailable.", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            context.packageManager.canRequestPackageInstalls()

    private fun installedPackageInfo(): PackageInfo {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageInfo(
                context.packageName,
                PackageManager.PackageInfoFlags.of(flags.toLong())
            )
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(context.packageName, flags)
        }
    }

    private fun packageVersionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode
        else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }

    private fun archivePackageInfo(apk: File): PackageInfo {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageArchiveInfo(
                apk.absolutePath,
                PackageManager.PackageInfoFlags.of(flags.toLong())
            )
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageArchiveInfo(apk.absolutePath, flags)
        }
        return info ?: throw IllegalArgumentException("The downloaded file is not a readable Android package.")
    }

    private fun validateApk(apk: File, expectedPackageId: String, expectedVersionCode: Long) {
        require(apk.isFile && apk.canRead() && apk.length() > 0L) {
            "The downloaded package is missing or incomplete."
        }
        require(expectedPackageId == context.packageName) {
            "The update belongs to a different application."
        }

        val archive = archivePackageInfo(apk)
        require(archive.packageName == context.packageName) {
            "The downloaded package does not match this application."
        }
        require(packageVersionCode(archive) == expectedVersionCode) {
            "The downloaded package version does not match the manifest."
        }

        val installed = installedPackageInfo()
        require(packageVersionCode(archive) > packageVersionCode(installed)) {
            "The downloaded package is not newer than the installed version."
        }
        verifySigningContinuity(archive, installed)
    }

    private fun verifySigningContinuity(archive: PackageInfo, installed: PackageInfo) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val candidate = archive.signingInfo
                ?: throw IllegalArgumentException("The downloaded package has no signing certificate.")
            val current = installed.signingInfo
                ?: throw IllegalStateException("The installed package has no signing information.")

            if (candidate.hasMultipleSigners() || current.hasMultipleSigners()) {
                val candidateSigners = candidate.apkContentsSigners.map { it.toCharsString() }.toSet()
                val installedSigners = current.apkContentsSigners.map { it.toCharsString() }.toSet()
                require(candidate.hasMultipleSigners() && current.hasMultipleSigners() &&
                    candidateSigners == installedSigners) {
                    "The downloaded package is signed with a different certificate."
                }
            } else {
                val installedSigner = current.apkContentsSigners.firstOrNull()
                    ?: throw IllegalStateException("The installed signing certificate is unavailable.")
                val candidateHistory = candidate.signingCertificateHistory.map { it.toCharsString() }.toSet()
                require(candidateHistory.contains(installedSigner.toCharsString())) {
                    "The downloaded package is signed with a different certificate."
                }
            }
        } else {
            @Suppress("DEPRECATION")
            val candidateSigners = archive.signatures?.map { it.toCharsString() }?.toSet()
            @Suppress("DEPRECATION")
            val installedSigners = installed.signatures?.map { it.toCharsString() }?.toSet()
            require(!candidateSigners.isNullOrEmpty() && candidateSigners == installedSigners) {
                "The downloaded package is signed with a different certificate."
            }
        }
    }

    private fun submitInstallSession(apk: File) {
        require(apk.isFile && apk.canRead() && apk.length() > 0L) {
            "The verified APK is no longer available."
        }

        val params = android.content.pm.PackageInstaller.SessionParams(
            android.content.pm.PackageInstaller.SessionParams.MODE_FULL_INSTALL
        ).apply {
            setAppPackageName(context.packageName)
            setSize(apk.length())
        }
        val installer = context.packageManager.packageInstaller
        val sessionId = installer.createSession(params)
        try {
            installer.openSession(sessionId).use { session ->
                FileInputStream(apk).use { input ->
                    session.openWrite("base.apk", 0L, apk.length()).use { output ->
                        input.copyTo(output, bufferSize = 64 * 1024)
                        session.fsync(output)
                    }
                }
                val callbackIntent = Intent(context, ApkInstallResultActivity::class.java).apply {
                    action = ApkInstallResultActivity.ACTION_INSTALL_STATUS
                    data = Uri.parse("packageinstaller://session/$sessionId")
                    putExtra(ApkInstallResultActivity.EXTRA_APK_PATH, apk.absolutePath)
                }
                val mutableFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    PendingIntent.FLAG_MUTABLE
                } else {
                    0
                }
                val callback = PendingIntent.getActivity(
                    context,
                    sessionId,
                    callbackIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or mutableFlag
                )
                session.commit(callback.intentSender)
            }
        } catch (error: Exception) {
            try {
                installer.abandonSession(sessionId)
            } catch (_: Exception) {
                // The session may already have been closed by the system.
            }
            throw error
        }
    }

    private fun openUnknownSourcesSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}")
            )
        } else {
            Intent(Settings.ACTION_SECURITY_SETTINGS)
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    fun dispose() = channel.setMethodCallHandler(null)

    companion object {
        const val CHANNEL = "com.awan.app/updater"
    }
}
