package com.serea.app

import android.app.DownloadManager
import android.content.Context
import android.net.Uri
import java.io.File

/**
 * Downloads the AI models with Android's own download service. It runs outside
 * the app, so it carries on when Serea is closed, waits out a lost connection
 * and resumes where it stopped.
 */
class ModelDownloads(private val context: Context) {
    private val manager = context.getSystemService(DownloadManager::class.java)
    private val prefs = context.getSharedPreferences("model_downloads", Context.MODE_PRIVATE)

    private fun file(name: String) = File(
        context.getExternalFilesDir(DIR) ?: error("The phone's storage isn't available."), name)

    /** state is one of: none, running, waiting, failed, done. */
    fun status(name: String, bytes: Long): Map<String, Any?> {
        val file = file(name)
        fun report(state: String, downloaded: Long = 0, reason: Int = 0) = mapOf(
            "state" to state, "downloaded" to downloaded, "reason" to reason, "path" to file.path)

        // Android may give the file its full size before the data arrives, so
        // the size alone doesn't prove that a download finished.
        if (prefs.getBoolean("done_$name", false) && file.length() == bytes) {
            return report("done", bytes)
        }
        val id = prefs.getLong("id_$name", -1)
        if (id == -1L) return report("none")
        manager.query(DownloadManager.Query().setFilterById(id)).use { c ->
            if (c == null || !c.moveToFirst()) return report("none") // cancelled by the user
            fun long(column: String) = c.getLong(c.getColumnIndexOrThrow(column))
            val downloaded = long(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR).coerceAtLeast(0)
            val reason = long(DownloadManager.COLUMN_REASON).toInt()
            return when (long(DownloadManager.COLUMN_STATUS).toInt()) {
                DownloadManager.STATUS_SUCCESSFUL ->
                    if (file.length() == bytes) {
                        prefs.edit().putBoolean("done_$name", true).apply()
                        report("done", bytes)
                    } else report("failed")
                DownloadManager.STATUS_FAILED -> report("failed", reason = reason)
                DownloadManager.STATUS_PAUSED -> report("waiting", downloaded, reason)
                else -> report("running", downloaded)
            }
        }
    }

    /** Leaves a finished or running download alone; otherwise starts afresh. */
    fun start(name: String, bytes: Long, url: String, title: String) {
        if (status(name, bytes)["state"] in setOf("done", "running", "waiting")) return
        cancel(name)
        val id = manager.enqueue(
            DownloadManager.Request(Uri.parse(url))
                .setTitle(title)
                .setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                .setDestinationInExternalFilesDir(context, DIR, name))
        prefs.edit().putLong("id_$name", id).apply()
    }

    /** Stops the download and removes what it saved so far. */
    fun cancel(name: String) {
        val id = prefs.getLong("id_$name", -1)
        if (id != -1L) manager.remove(id)
        prefs.edit().remove("id_$name").remove("done_$name").apply()
        file(name).delete()
    }

    private companion object {
        const val DIR = "models"
    }
}
