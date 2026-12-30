package com.example.studydeck_ai

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Ephemeral SAF read. No copy, path lookup, persistable grant, file deletion,
 * logging, or account identifiers. The calling Dart view must still discard
 * completed reads if its owner/generation changes.
 */
internal class PrivateDocumentPicker(private val activity: Activity) {
    companion object {
        private val nextRequest = AtomicInteger(24000)
        fun handlesRequest(code: Int): Boolean = code in 24000..29999
    }
    private val handler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private var closed = false
    private var requestCode: Int? = null
    private var pending: MethodChannel.Result? = null
    private var pdfAllowed = false
    private var read: Read? = null

    private class Read {
        val signal = CancellationSignal()
        val expired = AtomicBoolean(false)
        lateinit var timeout: Runnable
    }

    fun start(result: MethodChannel.Result, allowPdf: Boolean = false) {
        if (closed || requestCode != null || read != null || pending != null) {
            result.error("BUSY", null, null)
            return
        }
        val chooserCode = nextRequest.getAndIncrement()
        if (!handlesRequest(chooserCode)) {
            result.error("UNREADABLE", null, null)
            return
        }
        pending = result
        pdfAllowed = allowPdf
        requestCode = chooserCode
        try {
            activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                val types = mutableListOf("text/plain",
                    "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
                if (allowPdf) types.add("application/pdf")
                putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }, chooserCode)
        } catch (_: Exception) {
            requestCode = null
            fail("UNREADABLE")
        }
    }

    fun onResult(request: Int, code: Int, data: Intent?) {
        if (requestCode != request) return
        requestCode = null
        if (closed || pending == null) return
        if (code != Activity.RESULT_OK) {
            succeed(null)
            return
        }
        val uri = data?.data
        if (uri == null || uri.scheme != "content") {
            fail("UNSUPPORTED")
            return
        }
        val task = Read()
        val allowPdf = pdfAllowed
        pdfAllowed = false
        read = task
        task.timeout = Runnable {
            if (read === task) {
                task.expired.set(true)
                // The provider may ignore cancellation. Don't allow another
                // request until this worker actually returns.
                fail("UNREADABLE")
                cancelSignal(task)
            }
        }
        handler.postDelayed(task.timeout, 15000)
        try {
            executor.execute {
                var payload: Map<String, Any>? = null
                var error = "UNREADABLE"
                try {
                    payload = readUri(uri, task, allowPdf)
                } catch (rejected: PrivateDocumentBytes.Rejected) {
                    error = rejected.code
                } catch (_: Exception) {
                    // Never return URI, bytes, filename, or provider error text.
                }
                handler.post {
                    if (read === task) {
                        handler.removeCallbacks(task.timeout)
                        read = null
                        if (!closed && !task.expired.get()) {
                            if (payload != null) succeed(payload) else fail(error)
                        }
                    }
                }
            }
        } catch (_: Exception) {
            handler.removeCallbacks(task.timeout)
            read = null
            fail("UNREADABLE")
        }
    }

    private fun readUri(uri: Uri, task: Read, allowPdf: Boolean): Map<String, Any> {
        val resolver = activity.contentResolver
        var name: String? = null
        var size: Long? = null
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
            null, null, null, task.signal)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameColumn = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeColumn = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameColumn >= 0 && !cursor.isNull(nameColumn)) name = cursor.getString(nameColumn)
                if (sizeColumn >= 0 && !cursor.isNull(sizeColumn)) size = cursor.getLong(sizeColumn)
            }
        }
        val filename = PrivateDocumentBytes.validateName(name, allowPdf)
        if (size != null && size!! > PrivateDocumentBytes.MAX_BYTES)
            throw PrivateDocumentBytes.Rejected("OVERSIZED")
        if (task.expired.get()) throw PrivateDocumentBytes.Rejected("UNREADABLE")
        val bytes = resolver.openAssetFileDescriptor(uri, "r", task.signal)?.use { descriptor ->
            descriptor.createInputStream().use { stream ->
                PrivateDocumentBytes.read(stream, size) { task.expired.get() }
            }
        } ?: throw PrivateDocumentBytes.Rejected("UNREADABLE")
        return mapOf("filename" to filename, "bytes" to bytes)
    }

    private fun cancelSignal(task: Read) {
        // Cancellation may make a synchronous binder call to an unresponsive
        // provider. Never do that on Flutter's UI thread.
        Thread { try { task.signal.cancel() } catch (_: Exception) {} }.apply {
            isDaemon = true
            start()
        }
    }

    private fun succeed(value: Any?) {
        val result = pending
        pending = null
        result?.success(value)
    }

    private fun fail(code: String) {
        val result = pending
        pending = null
        result?.error(code, null, null)
    }

    fun close() {
        if (closed) return
        closed = true
        requestCode = null
        read?.let {
            handler.removeCallbacks(it.timeout)
            it.expired.set(true)
            cancelSignal(it)
        }
        fail("UNREADABLE")
        executor.shutdownNow()
    }
}
