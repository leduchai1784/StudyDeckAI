package com.example.studydeck_ai

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var privateDocumentPicker: PrivateDocumentPicker? = null
    private var privateDocumentChannel: MethodChannel? = null
    private var privatePdfPrototype: AndroidPrivatePdfPrototype? = null
    private var privatePdfPrototypeChannel: MethodChannel? = null
    private val reminderChannel = "studydeck/learning_reminder"
    private val notificationPermissionRequest = 7021
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        privateDocumentPicker = PrivateDocumentPicker(this)
        privateDocumentChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "studydeck/private_document").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "pick" && call.arguments == null) {
                    privateDocumentPicker?.start(result) ?: result.error("UNREADABLE", null, null)
                } else {
                    result.notImplemented()
                }
            }
        }
        // The isolated fixture packages assets only for its separately targeted
        // debug APK. Normal app builds never advertise or call this prototype.
        if (AndroidPrivatePdfPrototype.available(this)) {
            val prototype = AndroidPrivatePdfPrototype(this)
            privatePdfPrototype = prototype
            privatePdfPrototypeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
                "studydeck/private_pdf_prototype").apply {
                setMethodCallHandler { call, result ->
                    when {
                        call.method == "probe" && call.arguments == null -> prototype.probe(result)
                        call.method == "pickPdf" && call.arguments == null && prototype.ready ->
                            privateDocumentPicker?.start(result, allowPdf = true)
                                ?: result.error("UNREADABLE", null, null)
                        call.method == "parse" && call.arguments is ByteArray && prototype.ready ->
                            prototype.parse(call.arguments as ByteArray, result)
                        else -> result.notImplemented()
                    }
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, reminderChannel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "reconcileOwner" -> {
                            StudyReminderScheduler.reconcileOwner(this,
                                call.argument<String>("owner"),
                                call.argument<Boolean>("reset") ?: false)
                            result.success(true)
                        }
                        "status" -> result.success(StudyReminderScheduler.status(
                            this, requireNotNull(call.argument<String>("owner"))))
                        "requestPermission" -> {
                            // Validates the current owner before the OS prompt.
                            val status = StudyReminderScheduler.status(
                                this, requireNotNull(call.argument<String>("owner")))
                            if (status["permissionGranted"] == true) {
                                result.success(true)
                            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                PackageManager.PERMISSION_GRANTED) {
                                if (pendingPermission != null) {
                                    result.error("REMINDER_BUSY", null, null)
                                } else {
                                    pendingPermission = result
                                    try {
                                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                            notificationPermissionRequest)
                                    } catch (error: Exception) {
                                        pendingPermission = null
                                        throw error
                                    }
                                }
                            } else {
                                // Notifications may be disabled in Android
                                // settings, including channel-specific denial.
                                result.success(false)
                            }
                        }
                        "enable" -> result.success(StudyReminderScheduler.enable(this,
                            requireNotNull(call.argument<String>("owner")),
                            requireNotNull(call.argument<Int>("hour")),
                            requireNotNull(call.argument<Int>("minute"))))
                        "disable" -> result.success(StudyReminderScheduler.disable(
                            this, requireNotNull(call.argument<String>("owner"))))
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("REMINDER_FAILED", "Không thể xử lý nhắc nhở.", null)
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != notificationPermissionRequest) return
        val result = pendingPermission
        pendingPermission = null
        result?.success(StudyReminderScheduler.permissionGranted(this))
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        if (PrivateDocumentPicker.handlesRequest(requestCode)) {
            privateDocumentPicker?.onResult(requestCode, resultCode, data)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        privatePdfPrototypeChannel?.setMethodCallHandler(null)
        privatePdfPrototypeChannel = null
        privatePdfPrototype?.close()
        privatePdfPrototype = null
        privateDocumentChannel?.setMethodCallHandler(null)
        privateDocumentChannel = null
        privateDocumentPicker?.close()
        privateDocumentPicker = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        privatePdfPrototype?.close()
        privatePdfPrototype = null
        privateDocumentPicker?.close()
        privateDocumentPicker = null
        pendingPermission?.success(false)
        pendingPermission = null
        super.onDestroy()
    }
}
