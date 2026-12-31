package com.serea.app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    /** What was tapped on the home-screen widget, until Dart takes it. */
    private var widgetAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Reopening from Recents replays the old intent; don't redo the tap.
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) readWidgetAction(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readWidgetAction(intent)
    }

    private fun readWidgetAction(intent: Intent) {
        intent.getStringExtra(SereaWidget.EXTRA_ACTION)?.let { widgetAction = it }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val models = ModelDownloads(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serea/android")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "modelStatus" -> result.success(
                        models.status(call.argument("name")!!, call.argument<Number>("bytes")!!.toLong()))
                    "modelStart" -> {
                        models.start(
                            call.argument("name")!!,
                            call.argument<Number>("bytes")!!.toLong(),
                            call.argument("url")!!,
                            call.argument("title")!!)
                        result.success(null)
                    }
                    "modelCancel" -> {
                        models.cancel(call.argument("name")!!)
                        result.success(null)
                    }
                    "widgetUpdate" -> {
                        SereaWidget.save(applicationContext, call.arguments as String)
                        result.success(null)
                    }
                    "widgetTakeAction" -> {
                        result.success(widgetAction)
                        widgetAction = null
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
