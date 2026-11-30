package com.handwrittenletter.handwritten_letter

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        VideoEncoderHandler.register(flutterEngine.dartExecutor.binaryMessenger)
    }
}
