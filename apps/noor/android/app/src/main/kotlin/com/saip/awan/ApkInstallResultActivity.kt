package com.saip.awan

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.widget.Toast
import java.io.File

/**
 * Translucent trampoline for Android's PackageInstaller result callback.
 * The system launches this activity via PendingIntent; it forwards the
 * official confirmation intent instead of launching an activity from a
 * background BroadcastReceiver.
 */
class ApkInstallResultActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleInstallerResult(intent)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent == null) {
            finish()
            return
        }
        setIntent(intent)
        handleInstallerResult(intent)
    }

    private fun handleInstallerResult(result: Intent) {
        when (result.getIntExtra(
            PackageInstaller.EXTRA_STATUS,
            PackageInstaller.STATUS_FAILURE
        )) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val confirmation: Intent? =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        result.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                    } else {
                        result.getParcelableExtra(Intent.EXTRA_INTENT)
                    }

                if (confirmation == null) {
                    Toast.makeText(
                        this,
                        "تعذر فتح تأكيد تثبيت التحديث.",
                        Toast.LENGTH_LONG
                    ).show()
                    finish()
                    return
                }

                try {
                    confirmation.addFlags(Intent.FLAG_ACTIVITY_FORWARD_RESULT)
                    startActivity(confirmation)
                } catch (error: Exception) {
                    Log.e(TAG, "Android installation confirmation could not be opened.", error)
                    Toast.makeText(
                        this,
                        "تعذر فتح تأكيد تثبيت التحديث.",
                        Toast.LENGTH_LONG
                    ).show()
                    cleanupStagedApk(result)
                } finally {
                    finish()
                }
            }

            PackageInstaller.STATUS_SUCCESS -> {
                cleanupStagedApk(result)
                Toast.makeText(this, "اكتمل تثبيت التحديث.", Toast.LENGTH_SHORT).show()
                finish()
            }

            else -> {
                val status = result.getIntExtra(
                    PackageInstaller.EXTRA_STATUS,
                    PackageInstaller.STATUS_FAILURE
                )
                Log.w(TAG, "PackageInstaller failed with status=$status")
                cleanupStagedApk(result)
                Toast.makeText(this, "لم يكتمل تثبيت التحديث.", Toast.LENGTH_LONG).show()
                finish()
            }
        }
    }

    private fun cleanupStagedApk(result: Intent) {
        val path = result.getStringExtra(EXTRA_APK_PATH) ?: return
        try {
            val cachePrefix = cacheDir.canonicalPath + File.separator
            val stagedPath = File(path).canonicalPath
            if (stagedPath.startsWith(cachePrefix)) {
                File(stagedPath).delete()
                File("$stagedPath.part").delete()
            } else {
                Log.w(TAG, "Refusing to clean a path outside the private cache directory.")
            }
        } catch (error: Exception) {
            Log.w(TAG, "Could not clean the staged update package.", error)
        }
    }

    companion object {
        const val ACTION_INSTALL_STATUS = "com.saip.awan.action.UPDATE_INSTALL_STATUS"
        const val EXTRA_APK_PATH = "com.saip.awan.extra.UPDATE_APK_PATH"
        private const val TAG = "RafeeqakUpdater"
    }
}
