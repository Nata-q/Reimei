@file:Suppress("DEPRECATION")

package app.reimei.reimei

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Main-looper only (Flutter's default platform channel task queue and Activity callbacks).
 * Accepts contact metadata only; message content never crosses this channel.
 */
class MessageNotificationsChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    companion object {
        // BleMeshChannel uses 4821.
        private const val PERMISSIONS_REQUEST = 4822
        private const val CHANNEL_ID = "reimei_messages"
        private const val NOTIFICATION_ID = 1
        private const val TITLE = "Nouveau message"
        private const val PERMISSION_REQUESTED = "permission_requested"
    }

    private val methods = MethodChannel(messenger, "app.reimei/message_notifications")
    private val preferences =
        activity.getSharedPreferences("reimei_message_notifications", Context.MODE_PRIVATE)
    private val manager =
        activity.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private val permissionResults = mutableListOf<MethodChannel.Result>()
    private var disposed = false

    init {
        methods.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("notifications_closed", "Notification bridge closed.", null)
            return
        }
        when (call.method) {
            "requestPermissionOnce" -> {
                if (call.arguments != null) {
                    invalidArguments(result)
                    return
                }
                requestPermissionOnce(result)
            }
            "show", "cancel" -> {
                val arguments = call.arguments as? Map<*, *>
                val expectedKeys = if (call.method == "show") {
                    setOf("conversationId", "contactName")
                } else {
                    setOf("conversationId")
                }
                val conversationId = arguments?.get("conversationId") as? String
                val contactName = arguments?.get("contactName") as? String
                // Reject extra fields, including any accidental plaintext message payload.
                if (arguments?.keys != expectedKeys || conversationId.isNullOrEmpty() ||
                    (call.method == "show" && contactName == null)
                ) {
                    invalidArguments(result)
                    return
                }
                try {
                    if (call.method == "show") {
                        show(conversationId, contactName!!)
                    } else {
                        manager.cancel(notificationTag(conversationId), NOTIFICATION_ID)
                    }
                    result.success(null)
                } catch (_: SecurityException) {
                    // Permission may be revoked between checking it and posting.
                    result.success(null)
                } catch (_: RuntimeException) {
                    result.error("notifications_error", "Notification operation failed.", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun invalidArguments(result: MethodChannel.Result) {
        result.error("invalid_arguments", "Invalid notification metadata.", null)
    }

    private fun notificationsAllowed(): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) return false
        return Build.VERSION.SDK_INT < 24 || manager.areNotificationsEnabled()
    }

    private fun requestPermissionOnce(result: MethodChannel.Result) {
        // Join an outstanding request even if the system has already changed permission state
        // but has not delivered its callback yet.
        if (permissionResults.isNotEmpty()) {
            permissionResults.add(result)
            return
        }
        if (Build.VERSION.SDK_INT < 33 || notificationsAllowed()) {
            result.success(notificationsAllowed())
            return
        }
        if (preferences.getBoolean(PERMISSION_REQUESTED, false) ||
            activity.isFinishing || activity.isDestroyed
        ) {
            result.success(false)
            return
        }
        // Synchronous persistence is intentional: never show a dialog unless the one-shot
        // marker is on disk first, including across process death or a denied request.
        if (!preferences.edit().putBoolean(PERMISSION_REQUESTED, true).commit()) {
            result.success(false)
            return
        }
        permissionResults.add(result)
        try {
            activity.requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                PERMISSIONS_REQUEST,
            )
        } catch (_: RuntimeException) {
            finishPermissionRequest(false)
        }
    }

    fun onPermissionsResult(requestCode: Int) {
        if (disposed || requestCode != PERMISSIONS_REQUEST) return
        finishPermissionRequest(notificationsAllowed())
    }

    private fun finishPermissionRequest(granted: Boolean) {
        val pending = permissionResults.toList()
        permissionResults.clear()
        pending.forEach { it.success(granted) }
    }

    private fun notificationTag(conversationId: String) = "reimei_message:$conversationId"

    private fun notificationBuilder(): Notification.Builder =
        if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(activity, CHANNEL_ID)
        } else {
            Notification.Builder(activity)
        }

    @SuppressLint("MissingPermission")
    private fun show(conversationId: String, contactName: String) {
        if (!notificationsAllowed()) return
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Messages", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { lockscreenVisibility = Notification.VISIBILITY_PRIVATE },
            )
            if (manager.getNotificationChannel(CHANNEL_ID)?.importance ==
                NotificationManager.IMPORTANCE_NONE
            ) return
        }
        val launchIntent = Intent(activity, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pendingIntent = PendingIntent.getActivity(
            activity,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val publicVersion = notificationBuilder()
            .setSmallIcon(R.drawable.ic_message_notification)
            .setContentTitle(TITLE)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .build()
        val notification = notificationBuilder()
            .setSmallIcon(R.drawable.ic_message_notification)
            .setContentTitle(TITLE)
            .setContentText(contactName)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .build()
        // The full tag distinguishes conversations even when String.hashCode() collides.
        manager.notify(notificationTag(conversationId), NOTIFICATION_ID, notification)
    }

    fun dispose() {
        if (disposed) return
        disposed = true
        methods.setMethodCallHandler(null)
        finishPermissionRequest(false)
    }
}
