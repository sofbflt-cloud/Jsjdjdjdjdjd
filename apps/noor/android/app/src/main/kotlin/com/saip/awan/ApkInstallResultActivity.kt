package com.saip.awan

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.widget.Toast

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
                } finally {
                    finish()
                }
            }

            PackageInstaller.STATUS_SUCCESS -> {
                Toast.makeText(this, "اكتمل تثبيت التحديث.", Toast.LENGTH_SHORT).show()
                finish()
            }

            else -> {
                val status = result.getIntExtra(
                    PackageInstaller.EXTRA_STATUS,
                    PackageInstaller.STATUS_FAILURE
                )
                Log.w(TAG, "PackageInstaller failed with status=$status")
                Toast.makeText(this, "لم يكتمل تثبيت التحديث.", Toast.LENGTH_LONG).show()
                finish()
            }
        }
    }

    companion object {
        const val ACTION_INSTALL_STATUS = "com.saip.awan.action.UPDATE_INSTALL_STATUS"
        private const val TAG = "RafeeqakUpdater"
    }
}
