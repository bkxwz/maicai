package com.lijia.guacaibao

import android.annotation.TargetApi
import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.lijia.guacaibao/local_storage"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> {
                        val fileName = call.argument<String>("fileName")
                        val content = call.argument<String>("content")
                        val subDir = call.argument<String>("subDir") ?: "瓜菜宝"
                        if (fileName.isNullOrBlank() || content == null) {
                            result.error("INVALID_ARGS", "文件名或内容不能为空", null)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.error(
                                "UNSUPPORTED_SDK",
                                "Android 9 及以下需通过系统文件选择器保存",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val saved = saveJsonToDownloadsQ(fileName, content, subDir)
                                runOnUiThread { result.success(saved) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("SAVE_FAILED", e.message ?: "保存文件失败", null)
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @TargetApi(Build.VERSION_CODES.Q)
    private fun saveJsonToDownloadsQ(
        fileName: String,
        content: String,
        subDir: String,
    ): Map<String, String> {
        val cleanSubDir = subDir.trim().trim('/')
        val relativePath = if (cleanSubDir.isNotEmpty()) {
            "${Environment.DIRECTORY_DOWNLOADS}/$cleanSubDir"
        } else {
            Environment.DIRECTORY_DOWNLOADS
        }

        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
            put(MediaStore.Downloads.MIME_TYPE, "application/json")
            put(MediaStore.Downloads.RELATIVE_PATH, relativePath)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }

        val resolver = applicationContext.contentResolver
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("无法在下载目录创建备份文件")

        try {
            resolver.openOutputStream(uri)?.use { outputStream ->
                outputStream.write(content.toByteArray(Charsets.UTF_8))
                outputStream.flush()
            } ?: throw IllegalStateException("无法打开文件输出流")

            val doneValues = ContentValues().apply {
                put(MediaStore.Downloads.IS_PENDING, 0)
            }
            resolver.update(uri, doneValues, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }

        var actualName = fileName
        resolver.query(
            uri,
            arrayOf(MediaStore.Downloads.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(MediaStore.Downloads.DISPLAY_NAME)
                if (idx >= 0) {
                    val queried = cursor.getString(idx)
                    if (!queried.isNullOrBlank()) {
                        actualName = queried
                    }
                }
            }
        }

        return mapOf(
            "uri" to uri.toString(),
            "fileName" to actualName,
            "displayPath" to "$relativePath/$actualName",
        )
    }
}
