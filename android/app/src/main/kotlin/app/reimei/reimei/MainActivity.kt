package app.reimei.reimei

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var mesh: BleMeshChannel? = null
    private var notifications: MessageNotificationsChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        mesh?.dispose()
        mesh = BleMeshChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        notifications?.dispose()
        notifications = MessageNotificationsChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        mesh?.onPermissionsResult(requestCode)
        notifications?.onPermissionsResult(requestCode)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        mesh?.dispose()
        mesh = null
        notifications?.dispose()
        notifications = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        mesh?.dispose()
        mesh = null
        notifications?.dispose()
        notifications = null
        super.onDestroy()
    }
}
