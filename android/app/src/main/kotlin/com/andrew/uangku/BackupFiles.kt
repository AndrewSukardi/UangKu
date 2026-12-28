package com.andrew.uangku

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class BackupFiles(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val resolver get() = activity.contentResolver
    private val requestCode = 42107
    private var pending: MethodChannel.Result? = null
    private var payload: ByteArray? = null
    private var rememberProvider = false
    private val locations by lazy { activity.getSharedPreferences("backup_picker", Activity.MODE_PRIVATE) }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Picker already open", null)
            return
        }
        val save = call.method == "save"
        if (!save && call.method != "open") {
            result.notImplemented()
            return
        }
        pending = result
        try {
            val name = call.argument<String>("name")
            payload = call.argument<ByteArray>("bytes")
            if (save && call.argument<Boolean>("local") == true && Build.VERSION.SDK_INT >= 29) {
                val bytes = requireNotNull(payload)
                perform {
                    val values = ContentValues().apply {
                        put(MediaStore.Downloads.DISPLAY_NAME, name)
                        put(MediaStore.Downloads.MIME_TYPE, "application/octet-stream")
                        put(MediaStore.Downloads.IS_PENDING, 1)
                    }
                    val uri = requireNotNull(resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values))
                    try {
                        write(uri, bytes)
                        values.clear()
                        values.put(MediaStore.Downloads.IS_PENDING, 0)
                        check(resolver.update(uri, values, null, null) == 1)
                        "Downloads"
                    } catch (e: Exception) {
                        resolver.delete(uri, null, null)
                        throw e
                    }
                }
                return
            }
            val intent = Intent(if (save) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
            intent.type = if (save) call.argument<String>("mimeType") ?: "application/octet-stream" else "*/*"
            if (save) {
                rememberProvider = call.argument<Boolean>("local") == false
                intent.putExtra(Intent.EXTRA_TITLE, name)
                intent.putExtra(Intent.EXTRA_LOCAL_ONLY, call.argument<Boolean>("local") == true)
                if (Build.VERSION.SDK_INT >= 26 && rememberProvider) {
                    locations.getString("lastProviderUri", null)?.let {
                        intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(it))
                    }
                }
            }
            activity.startActivityForResult(intent, requestCode)
        } catch (e: Exception) {
            finish(null, true)
        }
    }

    fun onResult(request: Int, result: Int, data: Intent?): Boolean {
        if (request != requestCode) return false
        val uri = data?.data
        if (result != Activity.RESULT_OK || uri == null) {
            finish(null)
            return true
        }
        val bytes = payload
        perform {
            if (bytes == null) {
                val out = ByteArrayOutputStream()
                requireNotNull(resolver.openInputStream(uri)).use { input ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        require(out.size() + count <= 32 * 1024 * 1024)
                        out.write(buffer, 0, count)
                    }
                }
                val info = mutableMapOf<String, Any>("bytes" to out.toByteArray())
                // Some providers return only a display name or no metadata.
                runCatching {
                    resolver.query(uri, null, null, null, null)?.use { cursor ->
                        if (cursor.moveToFirst()) {
                            val name = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                            val modified = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
                            if (name >= 0) cursor.getString(name)?.let { info["name"] = it }
                            if (modified >= 0 && cursor.getLong(modified) > 0) {
                                info["modified"] = cursor.getLong(modified)
                            }
                        }
                    }
                }
                info
            } else {
                write(uri, bytes)
                val authority = uri.authority.orEmpty()
                val destination = when (authority) {
                    "com.android.externalstorage.documents", "com.android.providers.downloads.documents",
                    "com.android.providers.media.documents" -> "local"
                    "com.google.android.apps.docs.storage" -> "Google Drive"
                    else -> {
                        val pm = activity.packageManager
                        pm.resolveContentProvider(authority, 0)?.applicationInfo?.loadLabel(pm)?.toString()
                            ?: "Files"
                    }
                }
                if (rememberProvider && destination != "local") {
                    locations.edit().putString("lastProviderUri", uri.toString()).apply()
                }
                destination
            }
        }
        return true
    }

    private fun write(uri: Uri, bytes: ByteArray) {
        requireNotNull(resolver.openOutputStream(uri, "w")).use { it.write(bytes) }
    }

    private fun perform(action: () -> Any) {
        Thread {
            try {
                val value = action()
                activity.runOnUiThread { finish(value) }
            } catch (e: Exception) {
                activity.runOnUiThread { finish(null, true) }
            }
        }.start()
    }

    private fun finish(value: Any?, failed: Boolean = false) {
        val callback = pending
        pending = null
        payload = null
        rememberProvider = false
        if (failed) callback?.error("file", "File unavailable", null) else callback?.success(value)
    }
}
