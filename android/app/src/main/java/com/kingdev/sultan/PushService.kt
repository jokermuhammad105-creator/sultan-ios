package com.kingdev.sultan

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.net.HttpURLConnection
import java.net.URL

class PushService : FirebaseMessagingService() {

    companion object {
        private const val CHANNEL = "sultan_main"
        private const val KEY_TOKEN = "fcm_token"

        fun ensureChannel(ctx: Context) {
            if (Build.VERSION.SDK_INT >= 26) {
                val nm = ctx.getSystemService(NotificationManager::class.java)
                if (nm.getNotificationChannel(CHANNEL) == null) {
                    nm.createNotificationChannel(
                        NotificationChannel(CHANNEL, ctx.getString(R.string.channel_name), NotificationManager.IMPORTANCE_HIGH)
                    )
                }
            }
        }

        fun saveToken(ctx: Context, t: String) =
            MainActivity.prefs(ctx).edit().putString(KEY_TOKEN, t).apply()

        fun token(ctx: Context): String? = MainActivity.prefs(ctx).getString(KEY_TOKEN, null)
    }

    override fun onNewToken(token: String) = saveToken(this, token)

    override fun onMessageReceived(msg: RemoteMessage) {
        val d = msg.data
        val title = d["title"] ?: msg.notification?.title ?: getString(R.string.app_name)
        val body = d["body"] ?: msg.notification?.body ?: ""
        val tag = d["tag"]?.takeIf { it.isNotBlank() }
        val link = d["link"] ?: "/"
        val image = d["image"] ?: msg.notification?.imageUrl?.toString()

        ensureChannel(this)
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(MainActivity.EXTRA_LINK, link)
        val pi = PendingIntent.getActivity(
            this, (tag ?: title).hashCode(), open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val b = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_notify)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pi)

        image?.let { loadBitmap(it) }?.let {
            b.setLargeIcon(it).setStyle(NotificationCompat.BigPictureStyle().bigPicture(it).setSummaryText(body))
        }

        val nm = NotificationManagerCompat.from(this)
        if (!nm.areNotificationsEnabled()) return
        try {
            nm.notify(tag, if (tag != null) 1 else System.currentTimeMillis().toInt(), b.build())
        } catch (_: SecurityException) { }
    }

    private fun loadBitmap(url: String): Bitmap? = try {
        val full = if (url.startsWith("http")) url else MainActivity.ORIGIN + (if (url.startsWith("/")) url else "/$url")
        (URL(full).openConnection() as HttpURLConnection).run {
            connectTimeout = 5000; readTimeout = 8000
            inputStream.use { BitmapFactory.decodeStream(it) }
        }
    } catch (_: Exception) { null }
}
