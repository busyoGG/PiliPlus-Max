package com.max.piliplus

import android.Manifest
import android.content.ContentUris
import android.content.ContentProviderOperation
import android.content.ContentValues
import android.content.pm.PackageManager
import android.provider.CalendarContract
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone
import java.util.concurrent.Executors

/** Only touches events carrying this feature's exact ownership marker. */
class LiveCalendarHandler(private val activity: MainActivity, private val channel: MethodChannel) : MethodChannel.MethodCallHandler {
    companion object {
        const val REQUEST_CODE = 7218
        private val PERMISSIONS = arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
    }
    private val executor = Executors.newSingleThreadExecutor()
    private var permissionResult: MethodChannel.Result? = null

    init { channel.setMethodCallHandler(this) }

    private fun hasAccess() = PERMISSIONS.all {
        ContextCompat.checkSelfPermission(activity, it) == PackageManager.PERMISSION_GRANTED
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "requestAccess") {
            if (hasAccess()) result.success(true)
            else if (permissionResult != null) result.error("busy", "Calendar permission request pending", null)
            else {
                permissionResult = result
                ActivityCompat.requestPermissions(activity, PERMISSIONS, REQUEST_CODE)
            }
            return
        }
        if (call.method != "upsert" && call.method != "delete") {
            result.notImplemented()
            return
        }
        if (!hasAccess()) {
            result.error("permission", "Calendar access denied", null)
            return
        }
        executor.execute {
            try {
                val key = call.argument<String>("key") ?: error("Missing reservation key")
                require(key.matches(Regex("[0-9]+:[0-9]+")))
                val marker = "[PiliPlus-Max live reservation $key]"
                val existing = findEvent(call.argument<String>("eventId"), marker)
                if (call.method == "delete") {
                    if (existing != null) {
                        check(activity.contentResolver.delete(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, existing), null, null) == 1)
                    }
                    activity.runOnUiThread { result.success(null) }
                } else {
                    val start = call.argument<Number>("start")?.toLong() ?: error("Missing start")
                    val end = call.argument<Number>("end")?.toLong() ?: error("Missing end")
                    require(end > start && start > System.currentTimeMillis())
                    val calendarId = if (existing != null) eventCalendar(existing) else writableCalendar()
                    val values = ContentValues().apply {
                        put(CalendarContract.Events.CALENDAR_ID, calendarId)
                        put(CalendarContract.Events.TITLE, call.argument<String>("title"))
                        put(CalendarContract.Events.DESCRIPTION, call.argument<String>("description") + "\n" + marker)
                        put(CalendarContract.Events.DTSTART, start)
                        put(CalendarContract.Events.DTEND, end)
                        put(CalendarContract.Events.EVENT_TIMEZONE, TimeZone.getDefault().id)
                        put(CalendarContract.Events.HAS_ALARM, 1)
                    }
                    // Event and reminder commit atomically; failed reminders cannot
                    // leave an untracked event behind.
                    val operations = arrayListOf<ContentProviderOperation>()
                    if (existing == null) {
                        operations.add(ContentProviderOperation.newInsert(CalendarContract.Events.CONTENT_URI)
                            .withValues(values).build())
                    } else {
                        operations.add(ContentProviderOperation.newUpdate(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, existing))
                            .withValues(values).withExpectedCount(1).build())
                        operations.add(ContentProviderOperation.newDelete(CalendarContract.Reminders.CONTENT_URI)
                            .withSelection("event_id = ?", arrayOf(existing.toString())).build())
                    }
                    val reminder = ContentProviderOperation.newInsert(CalendarContract.Reminders.CONTENT_URI)
                        .withValue(CalendarContract.Reminders.MINUTES, 10)
                        .withValue(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT)
                    if (existing == null) reminder.withValueBackReference(CalendarContract.Reminders.EVENT_ID, 0)
                    else reminder.withValue(CalendarContract.Reminders.EVENT_ID, existing)
                    operations.add(reminder.build())
                    val results = activity.contentResolver.applyBatch(CalendarContract.AUTHORITY, operations)
                    val id = existing ?: ContentUris.parseId(results[0].uri ?: error("Missing event URI"))
                    activity.runOnUiThread { result.success(id.toString()) }
                }
            } catch (error: Exception) {
                activity.runOnUiThread { result.error("calendar", error.message, null) }
            }
        }
    }

    private fun findEvent(id: String?, marker: String): Long? {
        val resolver = activity.contentResolver
        val columns = arrayOf(CalendarContract.Events._ID, CalendarContract.Events.DESCRIPTION)
        // An id alone is never sufficient authority to mutate a calendar event.
        if (id?.toLongOrNull() != null) {
            resolver.query(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id.toLong()), columns,
                "deleted = 0", null, null)?.use { cursor ->
                if (cursor.moveToFirst() && cursor.getString(1)?.lines()?.contains(marker) == true) return cursor.getLong(0)
            }
        }
        resolver.query(CalendarContract.Events.CONTENT_URI, columns,
            "deleted = 0 AND description LIKE ?", arrayOf("%$marker%"), null)?.use { cursor ->
            while (cursor.moveToNext()) {
                if (cursor.getString(1)?.lines()?.contains(marker) == true) return cursor.getLong(0)
            }
        }
        return null
    }

    private fun eventCalendar(id: Long): Long {
        activity.contentResolver.query(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id),
            arrayOf(CalendarContract.Events.CALENDAR_ID), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) return cursor.getLong(0)
        }
        error("Calendar event not found")
    }

    private fun writableCalendar(): Long {
        activity.contentResolver.query(CalendarContract.Calendars.CONTENT_URI,
            arrayOf(CalendarContract.Calendars._ID, CalendarContract.Calendars.IS_PRIMARY),
            "visible = 1 AND calendar_access_level >= ?",
            arrayOf(CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR.toString()),
            "_id ASC")?.use { cursor ->
            var fallback: Long? = null
            // IS_PRIMARY is a computed provider column: read it from the
            // projection instead of relying on it as a database sort column.
            while (cursor.moveToNext()) {
                val id = cursor.getLong(0)
                if (cursor.getInt(1) == 1) return id
                if (fallback == null) fallback = id
            }
            if (fallback != null) return fallback
        }
        error("No writable calendar; configure a system calendar first")
    }

    fun onPermissionResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_CODE) return false
        permissionResult?.success(hasAccess())
        permissionResult = null
        return true
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        permissionResult?.success(false)
        permissionResult = null
        executor.shutdown()
    }
}
