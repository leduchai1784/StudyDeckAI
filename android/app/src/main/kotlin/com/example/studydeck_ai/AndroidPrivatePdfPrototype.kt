package com.example.studydeck_ai

import android.app.Activity
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.webkit.ConsoleMessage
import android.webkit.GeolocationPermissions
import android.webkit.PermissionRequest
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import org.json.JSONTokener
import java.io.ByteArrayInputStream
import java.util.Locale
import java.util.concurrent.atomic.AtomicInteger

/**
 * Debug-only isolated fixture, not an enabled product feature. No native
 * JavaScript bridge, arbitrary URL, network, disk document cache, or user data.
 * Every extraction creates and destroys a dedicated WebView and real JS worker.
 * The caller receives only the bounded JSON result and finite denial count.
 */
@Suppress("DEPRECATION")
internal class AndroidPrivatePdfPrototype(private val activity: Activity) {
    companion object {
        private const val ORIGIN = "https://studydeck-pdf.invalid"
        private const val ENTRY = "$ORIGIN/index.html"
        private const val ROOT = "studydeck_private_pdf"
        private const val MAX_BYTES = 256 * 1024
        private const val MAX_REPLY = 2 * 1024 * 1024
        private const val INPUT_SLICE = 16 * 1024
        private const val OUTPUT_SLICE = 8 * 1024
        private const val TIMEOUT_MS = 14000L
        private const val PROBE_TEXT = "Android local PDF readiness."
        private val assets = mapOf(
            "/index.html" to "text/html",
            "/controller.mjs" to "text/javascript",
            "/bridge.mjs" to "text/javascript",
            "/vendor/pdf.mjs" to "text/javascript",
            "/vendor/pdf.worker.mjs" to "text/javascript"
        )
        private val responseHeaders = mapOf(
            "Cache-Control" to "no-store",
            "X-Content-Type-Options" to "nosniff",
            "Content-Security-Policy" to "default-src 'none'; script-src 'self'; worker-src 'self'; connect-src 'none'; img-src 'none'; font-src 'none'; object-src 'none'; frame-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
        )

        fun available(activity: Activity): Boolean {
            if (Build.VERSION.SDK_INT < 26 ||
                (activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) == 0) return false
            return try {
                activity.assets.open("$ROOT/vendor/VERSION").bufferedReader().use { reader ->
                    reader.readLine() == "6.4.299" && reader.readLine() == null
                } && assets.keys.all { path ->
                    activity.assets.open(ROOT + path).use { it.read() >= 0 }
                }
            } catch (_: Exception) {
                false
            }
        }

        // A real minimal, synthetic PDF. Offsets are ASCII byte positions.
        private fun probePdf(): ByteArray {
            val stream = "BT /F1 12 Tf 20 100 Td ($PROBE_TEXT) Tj ET"
            val objects = listOf(
                "<< /Type /Catalog /Pages 2 0 R >>",
                "<< /Type /Pages /Count 1 /Kids [4 0 R] >>",
                "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << /Font << /F1 3 0 R >> >> /Contents 5 0 R >>",
                "<< /Length "+stream.length+" >>\nstream\n"+stream+"\nendstream"
            )
            val doc = StringBuilder("%PDF-1.7\n")
            val offsets = mutableListOf<Int>()
            objects.forEachIndexed { i, obj ->
                offsets.add(doc.length)
                doc.append("${i + 1} 0 obj\n").append(obj).append("\nendobj\n")
            }
            val xref = doc.length
            doc.append("xref\n0 6\n0000000000 65535 f \n")
            offsets.forEach { doc.append(String.format(Locale.US, "%010d 00000 n \n", it)) }
            doc.append("trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n")
                .append(xref).append("\n%%EOF\n")
            return doc.toString().toByteArray(Charsets.US_ASCII)
        }

        private fun status(code: String): String = JSONObject().put("status", code).toString()
    }

    var ready = false
        private set
    private var closed = false
    private val handler = Handler(Looper.getMainLooper())
    private var active: Task? = null

    private class Task(var base64: String, val done: (String, Int, Map<String, Any>) -> Unit) {
        var web: WebView? = null
        lateinit var timeout: Runnable
        val blocked = AtomicInteger(0)
        val seen = AtomicInteger(0)
        var phase = "page"
        var loadError = 0
        var consoleErrors = 0
        var loading = true
        var started = false
    }

    fun probe(result: MethodChannel.Result) {
        ready = false
        if (!available(activity)) {
            result.success(mapOf("ready" to false, "reason" to "assets_unavailable"))
            return
        }
        execute(probePdf()) { raw, blocked, diagnostic ->
            ready = try {
                val obj = JSONObject(raw)
                val pages = obj.optJSONArray("pages")
                !closed && blocked == 0 && obj.length() == 2 && obj.optString("status") == "ok" &&
                    pages != null && pages.length() == 1 && pages.optString(0) == PROBE_TEXT
            } catch (_: Exception) { false }
            val probeStatus = try { JSONObject(raw).optString("status").takeIf {
                it in setOf("ok", "invalid", "too_large", "too_complex", "encrypted", "unsupported", "no_text", "timeout", "unavailable")
            } ?: "invalid" } catch (_: Exception) { "invalid" }
            result.success(diagnostic + mapOf("ready" to ready, "status" to probeStatus,
                "blockedRequests" to blocked))
        }
    }

    fun parse(bytes: ByteArray, result: MethodChannel.Result) {
        if (!ready || closed) {
            result.error("UNAVAILABLE", null, null)
            return
        }
        execute(bytes) { raw, blocked, _ ->
            // No raw exception, filename, URL, or identity exposed.
            result.success(mapOf("reply" to raw, "blockedRequests" to blocked))
        }
    }

    private fun execute(bytes: ByteArray, done: (String, Int, Map<String, Any>) -> Unit) {
        if (closed || active != null) {
            done(status("unavailable"), 0, mapOf("stage" to "early"))
            return
        }
        if (bytes.size > MAX_BYTES) {
            done(status("too_large"), 0, mapOf("stage" to "early"))
            return
        }
        if (bytes.isEmpty()) {
            done(status("invalid"), 0, mapOf("stage" to "early"))
            return
        }
        val task = Task(Base64.encodeToString(bytes, Base64.NO_WRAP), done)
        active = task
        task.timeout = Runnable { finish(task, status("timeout")) }
        handler.postDelayed(task.timeout, TIMEOUT_MS)
        try {
            val web = WebView(activity)
            task.web = web
            web.settings.apply {
                javaScriptEnabled = true
                javaScriptCanOpenWindowsAutomatically = false
                setSupportMultipleWindows(false)
                allowFileAccess = false
                allowContentAccess = false
                allowFileAccessFromFileURLs = false
                allowUniversalAccessFromFileURLs = false
                domStorageEnabled = false
                databaseEnabled = false
                cacheMode = android.webkit.WebSettings.LOAD_NO_CACHE
                blockNetworkLoads = true
                blockNetworkImage = true
                setGeolocationEnabled(false)
                mediaPlaybackRequiresUserGesture = true
                safeBrowsingEnabled = false // no remote service for this sealed local engine
            }
            // This does not alter global cookie policy or other app WebViews.
            android.webkit.CookieManager.getInstance().setAcceptThirdPartyCookies(web, false)
            web.setNetworkAvailable(false)
            web.setDownloadListener { _, _, _, _, _ -> task.blocked.incrementAndGet() }
            web.webChromeClient = object : WebChromeClient() {
                override fun onConsoleMessage(consoleMessage: ConsoleMessage?): Boolean {
                    if (consoleMessage?.messageLevel() == ConsoleMessage.MessageLevel.ERROR) task.consoleErrors++
                    return true
                }
                override fun onPermissionRequest(request: PermissionRequest) { request.deny() }
                override fun onGeolocationPermissionsShowPrompt(origin: String?, callback: GeolocationPermissions.Callback?) {
                    callback?.invoke(origin, false, false)
                }
                override fun onShowFileChooser(webView: WebView?, filePathCallback: ValueCallback<Array<android.net.Uri>>?,
                    fileChooserParams: FileChooserParams?): Boolean {
                    filePathCallback?.onReceiveValue(null)
                    return true
                }
            }
            web.webViewClient = object : WebViewClient() {
                private fun response(url: String, method: String): WebResourceResponse {
                    val path = if (url.startsWith(ORIGIN + "/")) url.substring(ORIGIN.length) else ""
                    val mime = assets[path]
                    // Exact URL allowlist: no queries, fragments, redirects or external resources.
                    if (method == "GET" && mime != null && url == ORIGIN + path) {
                        try {
                            val flag = 1 shl assets.keys.indexOf(path)
                            task.seen.getAndUpdate { it or flag }
                            return WebResourceResponse(mime, "UTF-8", 200, "OK",
                                responseHeaders, activity.assets.open(ROOT + path))
                        } catch (_: Exception) {
                            // fall through and fail closed
                        }
                    }
                    task.blocked.incrementAndGet()
                    return WebResourceResponse("text/plain", "UTF-8", 403, "Forbidden",
                        responseHeaders, ByteArrayInputStream(ByteArray(0)))
                }
                override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse =
                    response(request.url.toString(), request.method)
                override fun shouldInterceptRequest(view: WebView?, url: String?): WebResourceResponse =
                    response(url ?: "", "")
                override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                    task.blocked.incrementAndGet()
                    return true
                }
                override fun shouldOverrideUrlLoading(view: WebView?, url: String?): Boolean {
                    task.blocked.incrementAndGet()
                    return true
                }
                override fun onPageFinished(view: WebView, url: String) {
                    if (active === task && url == ENTRY && task.loading) {
                        task.loading = false
                        task.phase = "controller"
                        waitForController(task)
                    }
                }
                override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                    task.loadError = error.errorCode
                    finish(task, status("unavailable"))
                }
                override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, errorResponse: WebResourceResponse) {
                    task.loadError = errorResponse.statusCode
                    finish(task, status("unavailable"))
                }
                override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                    task.phase = "renderer_gone"
                    finish(task, status("unavailable"))
                    return true
                }
            }
            web.loadUrl(ENTRY)
        } catch (_: Exception) {
            finish(task, status("unavailable"))
        }
    }

    private fun eval(task: Task, script: String, callback: (String) -> Unit) {
        if (active !== task) return
        try {
            val view = task.web
            if (view == null || view.url != ENTRY) {
                finish(task, status("unavailable"))
                return
            }
            view.evaluateJavascript(script) { raw ->
                if (active === task) {
                    try {
                        if (raw == null) finish(task, status("unavailable")) else callback(raw)
                    } catch (_: Exception) {
                        finish(task, status("unavailable"))
                    }
                }
            }
        } catch (_: Exception) {
            finish(task, status("unavailable"))
        }
    }

    private fun waitForController(task: Task) {
        eval(task, "typeof globalThis.studyDeckNativePdfAppend === 'function' && typeof globalThis.studyDeckNativePdfStart === 'function'") { raw ->
            if (raw == "true") {
                task.phase = "input"
                writeInput(task, 0)
            } else {
                handler.postDelayed({ if (active === task) waitForController(task) }, 50)
            }
        }
    }

    private fun writeInput(task: Task, offset: Int) {
        if (offset == task.base64.length) {
            task.base64 = ""
            task.started = true
            task.phase = "parser"
            eval(task, "globalThis.studyDeckNativePdfStart()") { raw ->
                if (raw == "true") poll(task) else finish(task, status("invalid"))
            }
            return
        }
        val end = minOf(task.base64.length, offset + INPUT_SLICE)
        // Encoded bytes are only base64 characters; never an interpolated raw string.
        val part = task.base64.substring(offset, end)
        eval(task, "globalThis.studyDeckNativePdfAppend('$part')") { raw ->
            if (raw == "true") writeInput(task, end) else finish(task, status("invalid"))
        }
    }

    private fun poll(task: Task) {
        if (!task.started) return
        eval(task, "globalThis.studyDeckNativePdfLength()") { raw ->
            val count = raw.toIntOrNull()
            when {
                count == -1 -> handler.postDelayed({ if (active === task) poll(task) }, 50)
                count == null || count <= 0 || count > MAX_REPLY -> finish(task, status("too_complex"))
                else -> { task.phase = "reply"; readReply(task, count, StringBuilder()) }
            }
        }
    }

    private fun readReply(task: Task, count: Int, out: StringBuilder) {
        if (out.length == count) {
            finish(task, out.toString())
            return
        }
        val length = minOf(OUTPUT_SLICE, count - out.length)
        eval(task, "globalThis.studyDeckNativePdfRead(${out.length},$length)") { raw ->
            val value = JSONTokener(raw).nextValue() as? String
            if (value == null || value.length != length) {
                finish(task, status("invalid"))
            } else {
                out.append(value)
                readReply(task, count, out)
            }
        }
    }

    private fun finish(task: Task, reply: String) {
        if (active !== task) return
        active = null
        task.base64 = ""
        handler.removeCallbacks(task.timeout)
        val web = task.web
        task.web = null
        try {
            web?.stopLoading()
            web?.destroy()
        } catch (_: Exception) {
            // Engine is no longer available; never retain a view for retry.
        }
        val blocked = task.blocked.get()
        val version = try {
            WebView.getCurrentWebViewPackage()?.versionName?.takeIf { it.matches(Regex("[0-9.]{1,40}")) }
                ?: "unknown"
        } catch (_: Exception) { "unknown" }
        task.done(if (blocked != 0) status("unavailable") else reply, blocked,
            mapOf("stage" to task.phase, "seenMask" to task.seen.get(),
                "loadError" to task.loadError, "consoleErrors" to task.consoleErrors,
                "webViewVersion" to version))
    }

    fun close() {
        closed = true
        ready = false
        active?.let { finish(it, status("unavailable")) }
    }
}
