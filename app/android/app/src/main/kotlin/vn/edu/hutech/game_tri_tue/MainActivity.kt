package vn.edu.hutech.game_tri_tue

import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neuro_play/profile_share")
            .setMethodCallHandler { call, result ->
                if (call.method != "shareImage") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.arguments as? ByteArray
                if (bytes == null || bytes.isEmpty() || bytes.size > 2 * 1024 * 1024) {
                    result.error("invalid_image", "Invalid profile preview", null)
                    return@setMethodCallHandler
                }
                try {
                    val directory = File(cacheDir, "profile_shares")
                    directory.mkdirs()
                    val expiry = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
                    directory.listFiles()?.filter { it.lastModified() < expiry }?.forEach { it.delete() }
                    val file = File.createTempFile("neuro-play-", ".png", directory)
                    file.writeBytes(bytes)
                    val uri = FileProvider.getUriForFile(this, "$packageName.profile_share", file)
                    val share = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newRawUri("Neuro Play", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(Intent.createChooser(share, "Chia sẻ hồ sơ"))
                    result.success(null)
                } catch (_: Exception) {
                    result.error("share_failed", "Unable to share profile preview", null)
                }
            }
    }
}
