package com.harekrishn.atozpdf

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import com.google.ar.core.ArCoreApk
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.scanfam.inbox")
        ch.setMethodCallHandler { call, result ->
            if (call.method == "root") result.success(File(filesDir, "inbox").path) else result.notImplemented()
        }
        channel = ch
        // Tells the app whether Google AR (ARCore) is ready on this phone. Phones without it use the flat-sheet Area.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.scanfam.ar").setMethodCallHandler { call, result ->
            if (call.method == "supported") {
                result.success(ArCoreApk.getInstance().checkAvailability(this) == ArCoreApk.Availability.SUPPORTED_INSTALLED)
            } else {
                result.notImplemented()
            }
        }
        importFrom(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        importFrom(intent)
    }

    /** Copies files opened or shared with ScanFam into inbox/ImportQueue/<id>/, the same place the iPhone uses. */
    @Suppress("DEPRECATION")
    private fun importFrom(intent: Intent?) {
        if (intent == null) return
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.let { uris.add(it) }
            Intent.ACTION_SEND -> (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))?.let { uris.add(it) }
            Intent.ACTION_SEND_MULTIPLE ->
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.addAll(it) }
            else -> return
        }
        // Handled once: a screen turn or a return to the app must not import the same files again.
        setIntent(Intent(Intent.ACTION_MAIN))
        if (uris.isEmpty()) return
        Thread {
            val batch = File(File(filesDir, "inbox"), "ImportQueue/${UUID.randomUUID()}")
            batch.mkdirs()
            var n = 0
            for (uri in uris) {
                val ext = extensionOf(uri)
                if (ext == null) {
                    Log.w("ScanFam", "Skipped a shared file of an unsupported type: $uri")
                    continue
                }
                val name = String.format("%03d.%s", n, ext)
                try {
                    val part = File(batch, "$name.part")
                    contentResolver.openInputStream(uri)!!.use { input -> part.outputStream().use { input.copyTo(it) } }
                    part.renameTo(File(batch, name))
                    n++
                } catch (e: Exception) {
                    Log.e("ScanFam", "Could not copy a shared file: $uri", e)
                }
            }
            if (n == 0) batch.deleteRecursively()
            Handler(Looper.getMainLooper()).post { channel?.invokeMethod("inboxChanged", null) }
        }.start()
    }

    private fun extensionOf(uri: Uri): String? {
        val mime = (contentResolver.getType(uri) ?: "").lowercase()
        var name = ""
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) name = (it.getString(0) ?: "").lowercase()
            }
        } catch (_: Exception) {
        }
        if (name.isEmpty()) name = (uri.lastPathSegment ?: "").lowercase()
        return when {
            mime == "application/pdf" || name.endsWith(".pdf") -> "pdf"
            mime.contains("wordprocessingml.document") || name.endsWith(".docx") -> "docx"
            mime == "image/png" || name.endsWith(".png") -> "png"
            mime == "image/jpeg" || name.endsWith(".jpg") || name.endsWith(".jpeg") -> "jpg"
            else -> null
        }
    }
}
