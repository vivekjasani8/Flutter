package com.vivekjasani.bead_bloom

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createReminderChannel()
    }

    /**
     * The channel the dailyReminder Cloud Function sends to, so players can
     * turn reminders off on their own in Android's settings. Creating it
     * again is harmless (Android keeps the player's choices).
     */
    private fun createReminderChannel() {
        val channel = NotificationChannel(
            REMINDER_CHANNEL,
            getString(R.string.reminder_channel_name),
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = getString(R.string.reminder_channel_description)
        }
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(channel)
    }

    companion object {
        const val REMINDER_CHANNEL = "daily_reminder"
    }
}
