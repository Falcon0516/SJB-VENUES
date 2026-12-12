package edu.sjbit.venuehub.venue_booking_app

import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DOWNLOADS_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != METHOD_SAVE_TO_DOWNLOADS) {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val bytes = call.argument<ByteArray>("bytes")
            val fileName = call.argument<String>("fileName")
            val mimeType = call.argument<String>("mimeType")

            if (bytes == null || bytes.isEmpty() || fileName.isNullOrBlank()) {
                result.error(
                    "INVALID_ARGUMENTS",
                    "Non-empty bytes and fileName are required.",
                    null,
                )
                return@setMethodCallHandler
            }

            ioExecutor.execute {
                try {
                    val savedLocation = saveToPublicDownloads(
                        bytes = bytes,
                        rawFileName = fileName,
                        rawMimeType = mimeType,
                    )
                    mainHandler.post { result.success(savedLocation) }
                } catch (err: Exception) {
                    mainHandler.post {
                        result.error(
                            "SAVE_FAILED",
                            err.message ?: "Unable to save file to Downloads.",
                            null,
                        )
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    private fun saveToPublicDownloads(
        bytes: ByteArray,
        rawFileName: String,
        rawMimeType: String?,
    ): String {
        val safeName = sanitizeFileName(rawFileName)
        val safeMime = rawMimeType?.trim()?.takeIf { it.isNotEmpty() }
            ?: "application/octet-stream"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = applicationContext.contentResolver
            val relativeDir = "${Environment.DIRECTORY_DOWNLOADS}/$APP_DOWNLOADS_SUBDIR"
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                put(MediaStore.Downloads.MIME_TYPE, safeMime)
                put(MediaStore.Downloads.RELATIVE_PATH, relativeDir)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IOException("Failed to create MediaStore Downloads entry.")

            try {
                resolver.openOutputStream(uri)?.use { stream ->
                    stream.write(bytes)
                    stream.flush()
                } ?: throw IOException("Failed to open output stream for $safeName.")

                val published = ContentValues().apply {
                    put(MediaStore.Downloads.IS_PENDING, 0)
                }
                resolver.update(uri, published, null, null)
                return "Downloads/$APP_DOWNLOADS_SUBDIR/$safeName"
            } catch (err: Throwable) {
                resolver.delete(uri, null, null)
                throw err
            }
        }

        @Suppress("DEPRECATION")
        val publicDownloads = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_DOWNLOADS,
        )
        val targetDir = File(publicDownloads, APP_DOWNLOADS_SUBDIR)
        if (!targetDir.exists() && !targetDir.mkdirs()) {
            throw IOException("Unable to create Downloads directory.")
        }
        val targetFile = File(targetDir, safeName)
        FileOutputStream(targetFile).use { stream ->
            stream.write(bytes)
            stream.flush()
        }
        MediaScannerConnection.scanFile(
            applicationContext,
            arrayOf(targetFile.absolutePath),
            arrayOf(safeMime),
            null,
        )
        return targetFile.absolutePath
    }

    private fun sanitizeFileName(raw: String): String {
        val cleaned = raw
            .trim()
            .replace(Regex("[/\\\\:*?\"<>|]"), "_")
        if (cleaned.isEmpty() || cleaned == "." || cleaned == "..") {
            throw IllegalArgumentException("Invalid fileName.")
        }
        return cleaned
    }

    private companion object {
        const val DOWNLOADS_CHANNEL = "edu.sjbit.venuehub/downloads"
        const val METHOD_SAVE_TO_DOWNLOADS = "saveToDownloads"
        const val APP_DOWNLOADS_SUBDIR = "SJB Venue Hub"
    }
}
