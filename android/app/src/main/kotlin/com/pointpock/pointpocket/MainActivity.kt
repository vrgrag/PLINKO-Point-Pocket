package com.pointpock.pointpocket

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// ============================================================
// MainActivity — Point Pocket native shell + upload bridge
// ============================================================
// The WebView surfaces <input type="file"> via
// `AndroidWebViewController.setOnShowFileSelector`. That callback
// hops here over the "pocket/native_pick" MethodChannel and returns
// the picked content:// URIs back to the WebView.
//
// Dependency-free: no file_picker plugin.  file_picker >= 10.x is
// Kotlin-only and its bundled KGP fights Flutter's built-in Kotlin
// support (see gray_part_pitfalls.md §1).
// ============================================================
class MainActivity : FlutterActivity() {

    // Must match the MethodChannel name used in
    // lib/portal/portal_screen.dart → `MethodChannel('pocket/native_pick')`.
    private val bridgeName = "pocket/native_pick"
    private val chooserRequest = 0x4B3F
    private var pendingResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, bridgeName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> {
                        val multiple = call.argument<Boolean>("multiple") ?: false
                        val mimes = call.argument<List<String>>("mimeTypes")
                            ?: emptyList()
                        launchChooser(multiple, mimes, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun launchChooser(
        multiple: Boolean,
        mimes: List<String>,
        result: MethodChannel.Result,
    ) {
        // Cancel any abandoned pending request before starting a new one.
        pendingResult?.success(emptyList<String>())
        pendingResult = result

        val cleanMimes = mimes.filter { it.contains("/") }
        val pick = Intent(Intent.ACTION_GET_CONTENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
            when {
                cleanMimes.isEmpty() -> type = "*/*"
                cleanMimes.size == 1 -> type = cleanMimes[0]
                else -> {
                    type = "*/*"
                    putExtra(Intent.EXTRA_MIME_TYPES, cleanMimes.toTypedArray())
                }
            }
        }

        try {
            startActivityForResult(Intent.createChooser(pick, null), chooserRequest)
        } catch (e: Exception) {
            pendingResult = null
            result.success(emptyList<String>())
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != chooserRequest) return

        val pending = pendingResult
        pendingResult = null
        if (pending == null) return

        if (resultCode != Activity.RESULT_OK || data == null) {
            pending.success(emptyList<String>())
            return
        }

        val uris = ArrayList<String>()
        val clip = data.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                uris.add(clip.getItemAt(i).uri.toString())
            }
        } else {
            data.data?.let { uris.add(it.toString()) }
        }
        pending.success(uris)
    }
}
