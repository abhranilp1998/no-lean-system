package dev.abhranilpaul.intent

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    private var places: PlaceBridge? = null
    override fun configureFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        RestrictionBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        places = PlaceBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }
    override fun onResume() { super.onResume(); places?.foreground = true }
    override fun onPause() { places?.background(); super.onPause() }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        places?.permissionResult(requestCode)
    }
}
