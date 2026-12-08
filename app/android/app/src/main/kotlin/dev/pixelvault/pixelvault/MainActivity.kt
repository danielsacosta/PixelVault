package dev.pixelvault.pixelvault

import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.InputStream

/**
 * Hands photos, audios and videos other apps share with PixelVault (share sheet, "Open with")
 * to Dart over `pixelvault/incoming`: `takeInitial` returns the file that
 * launched the app, and `file` pushes files that arrive while it runs.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pending: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takeInitial") {
                    result.success(pending)
                    pending = null
                } else {
                    result.notImplemented()
                }
            }
        }
        pending = consume(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        consume(intent)?.let { channel?.invokeMethod("file", it) }
    }

    /** Reads the shared file once; the intent is then marked as handled. */
    private fun consume(intent: Intent?): ByteArray? {
        if (intent == null) return null
        val uri = when (intent.action) {
            Intent.ACTION_SEND -> streamOf(intent)
            Intent.ACTION_VIEW -> intent.data
            else -> null
        } ?: return null
        intent.action = Intent.ACTION_MAIN
        return try {
            contentResolver.openInputStream(uri)?.use(::readLimited)
        } catch (e: Exception) {
            null
        }
    }

    private fun streamOf(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    /** Photos are a few MB; refuse anything absurd instead of running out of memory. */
    private fun readLimited(input: InputStream): ByteArray? {
        val out = ByteArrayOutputStream()
        val buf = ByteArray(64 * 1024)
        var total = 0
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            total += n
            if (total > MAX_BYTES) return null
            out.write(buf, 0, n)
        }
        return out.toByteArray()
    }

    companion object {
        private const val CHANNEL = "pixelvault/incoming"
        private const val MAX_BYTES = 256 * 1024 * 1024
    }
}
