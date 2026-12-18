package top.lilua.memes_manager

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Besides hosting Flutter, receives the files other apps share with this one
 * or open in it.
 *
 * Shared content is only readable while the share lasts, so it is copied into
 * the cache and Flutter is given plain file paths.
 */
class MainActivity : FlutterActivity() {
    private val pending = mutableListOf<Uri>()
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        collect(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method != "take") return@setMethodCallHandler result.notImplemented()
                val uris = pending.toList()
                pending.clear()
                worker.execute {
                    val paths = uris.mapIndexedNotNull { index, uri -> copyToCache(uri, index) }
                    main.post { result.success(paths) }
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "accentColor") result.success(accentColor()) else result.notImplemented()
            }
    }

    /** The accent the system drew from the wallpaper, on Android 12 and later. */
    private fun accentColor(): Int? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getColor(android.R.color.system_accent1_500)
        } else {
            null
        }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (collect(intent)) channel?.invokeMethod("shared", null)
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    /** Remembers what [intent] shares. Returns whether it shared anything. */
    private fun collect(intent: Intent?): Boolean {
        val uris = when (intent?.action) {
            Intent.ACTION_SEND -> listOfNotNull(intent.streamExtra())
            Intent.ACTION_SEND_MULTIPLE -> intent.streamExtras()
            Intent.ACTION_VIEW -> listOfNotNull(intent.data)
            else -> emptyList()
        }
        // The same intent comes back when the activity is recreated.
        intent?.action = Intent.ACTION_MAIN
        pending += uris
        return uris.isNotEmpty()
    }

    private fun copyToCache(uri: Uri, index: Int): String? = try {
        val shared = File(cacheDir, "shared").apply { mkdirs() }
        // Copies are read right away, so day old ones are leftovers.
        val expired = System.currentTimeMillis() - 24 * 60 * 60 * 1000
        shared.listFiles()?.filter { it.lastModified() < expired }?.forEach { it.deleteRecursively() }

        // A directory per file keeps the name the file came with, even when
        // two files share it.
        val directory = File(shared, "${System.currentTimeMillis()}-$index").apply { mkdirs() }
        val target = File(directory, displayName(uri))
        contentResolver.openInputStream(uri)?.use { input ->
            target.outputStream().use { output -> input.copyTo(output) }
            target.path
        }
    } catch (_: Exception) {
        // A file that cannot be read is left out, the others still arrive.
        null
    }

    private fun displayName(uri: Uri): String {
        val name = contentResolver
            .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
        return (name ?: uri.lastPathSegment ?: "meme").replace(Regex("[\\\\/]"), "_")
    }

    private fun Intent.streamExtra(): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            getParcelableExtra(Intent.EXTRA_STREAM)
        }

    private fun Intent.streamExtras(): List<Uri> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            getParcelableArrayListExtra(Intent.EXTRA_STREAM)
        }.orEmpty()

    private companion object {
        const val CHANNEL = "top.lilua.memes_manager/share"
        const val SYSTEM_CHANNEL = "top.lilua.memes_manager/system"
    }
}
