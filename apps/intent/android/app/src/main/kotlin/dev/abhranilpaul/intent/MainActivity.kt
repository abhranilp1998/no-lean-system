package dev.abhranilpaul.intent

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: io.flutter.embedding.engine.FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        RestrictionBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }
}
