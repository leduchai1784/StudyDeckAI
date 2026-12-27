package com.example.studydeck_ai

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.util.UUID

private data class Reminder(
    val hour: Int, val minute: Int, val token: String, val due: Long
)

private data class ReminderState(
    val owner: String? = null, val reminder: Reminder? = null, val lastDay: Int = 0
)

/**
 * Only an opaque owner hash and an opted-in time reside in no-backup storage.
 * No learner data is fetched by a broadcast, and notification text is generic.
 * Calls and broadcasts run in this application's default/main process.
 */
internal object StudyReminderScheduler {
    private const val CHANNEL_ID = "study_reminder"
    private const val NOTIFICATION_ID = 4173
    private const val REQUEST_CODE = 4173
    const val ALARM_ACTION = "com.example.studydeck_ai.STUDY_REMINDER"
    private val ownerPattern = Regex("^[0-9a-f]{64}$")
    private val tokenPattern = Regex("^[0-9a-f-]{36}$")

    private fun file(context: Context) =
        AtomicFile(File(context.noBackupFilesDir, "study_reminder_v1.json"))

    private fun read(context: Context): ReminderState {
        val raw = try {
            file(context).readFully().toString(Charsets.UTF_8)
        } catch (_: FileNotFoundException) {
            return ReminderState()
        }
        val json = JSONObject(raw)
        val owner = if (json.isNull("owner")) null else json.getString("owner")
        require(owner == null || ownerPattern.matches(owner))
        val last = json.optInt("lastDay", 0)
        require(last >= 0)
        val reminder = if (json.isNull("reminder")) null else {
            val value = json.getJSONObject("reminder")
            val hour = value.getInt("hour")
            val minute = value.getInt("minute")
            val token = value.getString("token")
            val due = value.getLong("due")
            require(owner != null && hour in 0..23 && minute in 0..59 &&
                tokenPattern.matches(token) && due > 0)
            Reminder(hour, minute, token, due)
        }
        return ReminderState(owner, reminder, last)
    }

    private fun write(context: Context, state: ReminderState) {
        val atomic = file(context)
        val reminder = state.reminder?.let {
            JSONObject().put("hour", it.hour).put("minute", it.minute)
                .put("token", it.token).put("due", it.due)
        }
        val json = JSONObject().put("owner", state.owner ?: JSONObject.NULL)
            .put("reminder", reminder ?: JSONObject.NULL).put("lastDay", state.lastDay)
        val stream = atomic.startWrite()
        try {
            stream.write(json.toString().toByteArray(Charsets.UTF_8))
            atomic.finishWrite(stream)
        } catch (error: Exception) {
            atomic.failWrite(stream)
            throw error
        }
    }

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun alarms(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    fun permissionGranted(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED) return false
        val manager = notifications(context)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
            !manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL_ID)?.importance ==
            NotificationManager.IMPORTANCE_NONE) return false
        return true
    }

    private fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications(context).createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Nhắc nhở học tập",
                    NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Nhắc học tiếng Anh hằng ngày"
                }
            )
        }
    }

    private fun intent(context: Context, reminder: Reminder) =
        Intent(context, StudyReminderReceiver::class.java).apply {
            action = ALARM_ACTION
            // Distinct identity avoids updating an already delivered alarm's
            // payload when the learner changes their time or account.
            data = Uri.parse("studydeck-reminder://alarm/${reminder.token}/${reminder.due}")
            putExtra("token", reminder.token)
            putExtra("due", reminder.due)
        }

    private fun alarmPending(context: Context, reminder: Reminder, flags: Int) =
        PendingIntent.getBroadcast(context, REQUEST_CODE, intent(context, reminder),
            flags or PendingIntent.FLAG_IMMUTABLE)

    private fun cancelAlarm(context: Context, reminder: Reminder?) {
        if (reminder == null) return
        val pending = alarmPending(context, reminder, PendingIntent.FLAG_NO_CREATE)
        if (pending != null) {
            alarms(context).cancel(pending)
            pending.cancel()
        }
    }

    private fun arm(context: Context, reminder: Reminder) {
        val pending = requireNotNull(alarmPending(context, reminder,
            PendingIntent.FLAG_UPDATE_CURRENT))
        // User-requested approximate daily reminder. No exact alarm permission.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarms(context).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.due, pending)
        } else {
            alarms(context).set(AlarmManager.RTC_WAKEUP, reminder.due, pending)
        }
    }

    private fun persistCleared(context: Context, old: ReminderState, next: ReminderState) {
        // Persist disabled first: even a callback already queued cannot notify.
        // If persistence fails, do not intentionally leave the old alarm
        // active. Delete only this feature's no-backup record and propagate the
        // error so the UI never reports a successful change.
        try {
            write(context, next)
        } catch (error: Exception) {
            file(context).delete()
            throw error
        } finally {
            try {
                cancelAlarm(context, old.reminder)
            } finally {
                notifications(context).cancel(NOTIFICATION_ID)
            }
        }
    }

    private fun clearReminder(context: Context, state: ReminderState) =
        persistCleared(context, state, state.copy(reminder = null))

    private fun requireOwner(context: Context, owner: String): ReminderState {
        require(ownerPattern.matches(owner))
        val state = read(context)
        require(state.owner == owner)
        return state
    }

    private fun replace(context: Context, state: ReminderState, next: Reminder) {
        // An old callback cannot deliver once the new due/token is persisted.
        write(context, state.copy(reminder = next))
        try {
            cancelAlarm(context, state.reminder)
            arm(context, next)
        } catch (error: Exception) {
            clearReminder(context, state.copy(reminder = next))
            throw error
        }
    }

    /**
     * Called by Dart at process startup and every UserScope generation change,
     * including logout/relogin to the same owner. No permission prompt here.
     */
    fun reconcileOwner(context: Context, owner: String?, reset: Boolean) {
        require(owner == null || ownerPattern.matches(owner))
        val state = try {
            read(context)
        } catch (_: Exception) {
            // Corrupt old data cannot be safely interpreted. No old callback
            // can notify with the replacement state, even if still queued.
            write(context, ReminderState(owner))
            notifications(context).cancel(NOTIFICATION_ID)
            return
        }
        if (ReminderAlarmPolicy.mustReset(state.owner, owner, reset)) {
            persistCleared(context, state, ReminderState(owner))
        } else {
            // Re-arm after OS force-stop/app update on the next app launch.
            restore(context, state, preserveDue = true)
        }
    }

    fun status(context: Context, owner: String): Map<String, Any?> {
        var state = requireOwner(context, owner)
        val allowed = permissionGranted(context)
        if (!allowed && state.reminder != null) {
            clearReminder(context, state)
            state = state.copy(reminder = null)
        }
        val reminder = state.reminder
        return mapOf("enabled" to (reminder != null && allowed),
            "permissionGranted" to allowed, "minuteOfDay" to
                reminder?.let { it.hour * 60 + it.minute })
    }

    fun enable(context: Context, owner: String, hour: Int, minute: Int): Map<String, Any?> {
        val state = requireOwner(context, owner)
        require(hour in 0..23 && minute in 0..59)
        createChannel(context)
        if (!permissionGranted(context)) return status(context, owner)
        val due = ReminderClock.next(System.currentTimeMillis(), hour, minute, state.lastDay)
        replace(context, state, Reminder(hour, minute, UUID.randomUUID().toString(), due))
        return status(context, owner)
    }

    fun disable(context: Context, owner: String): Map<String, Any?> {
        clearReminder(context, requireOwner(context, owner))
        return status(context, owner)
    }

    private fun restore(context: Context, state: ReminderState, preserveDue: Boolean) {
        val old = state.reminder ?: return
        if (state.owner == null || !permissionGranted(context)) {
            clearReminder(context, state)
            return
        }
        val now = System.currentTimeMillis()
        if (preserveDue &&
            (old.due > now || ReminderClock.canDeliver(now, old.due, state.lastDay))) {
            // Same identity and due: calling set again replaces the alarm.
            try {
                arm(context, old)
            } catch (error: Exception) {
                clearReminder(context, state)
                throw error
            }
        } else {
            val due = ReminderClock.next(now, old.hour, old.minute, state.lastDay)
            replace(context, state, old.copy(due = due))
        }
    }

    fun onSystemScheduleChange(context: Context) {
        restore(context, read(context), preserveDue = false)
    }

    fun onAlarm(context: Context, intent: Intent) {
        val state = read(context)
        val old = state.reminder ?: return
        if (state.owner == null || !ReminderAlarmPolicy.matches(old.token, old.due,
                intent.getStringExtra("token"), intent.getLongExtra("due", -1L))) return
        val now = System.currentTimeMillis()
        if (now < old.due) return
        if (!permissionGranted(context)) {
            clearReminder(context, state)
            return
        }
        val deliver = ReminderClock.canDeliver(now, old.due, state.lastDay)
        val last = if (deliver) ReminderClock.dayKey(now) else state.lastDay
        val due = ReminderClock.next(now, old.hour, old.minute, last)
        // Commit tomorrow's identity before showing today's notification;
        // a repeated or delayed callback cannot deliver twice.
        replace(context, state.copy(lastDay = last), old.copy(due = due))
        if (deliver && permissionGranted(context)) post(context)
    }

    private fun post(context: Context) {
        val launch = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(context, NOTIFICATION_ID, launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            Notification.Builder(context, CHANNEL_ID)
        else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        notifications(context).notify(NOTIFICATION_ID, builder
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("StudyDeck AI")
            .setContentText("Đến giờ học tiếng Anh rồi!")
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .build())
    }
}

/** Explicit, non-exported alarm target. Never accepts an arbitrary reminder. */
class StudyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != StudyReminderScheduler.ALARM_ACTION) return
        try {
            StudyReminderScheduler.onAlarm(context, intent)
        } catch (_: Exception) {
            // Fail closed; never surface corrupt/stale state as a notification.
        }
    }
}

/** Rebuild the opted-in local wall-clock alarm after reboot/time changes. */
class StudyReminderSystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in setOf(Intent.ACTION_BOOT_COMPLETED,
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
                Intent.ACTION_MY_PACKAGE_REPLACED)) return
        try {
            StudyReminderScheduler.onSystemScheduleChange(context)
        } catch (_: Exception) {
            // A later app launch can retry; no notification on this path.
        }
    }
}
