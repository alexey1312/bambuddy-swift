package layerbay.ui

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.BitmapFactory
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject

/// One notification for each print that runs. `ProgressService` keeps them fresh.
internal object Progress {
    private const val CHANNEL = "progress"
    /// The messages about a printer have its number and a tag.
    private const val FIRST_ID = 1000
    /// Without the service, no one removes an old notification.
    private const val LIFE = 60 * 60 * 1000L

    @Volatile
    var service: ProgressService? = null

    /// The last answer with a print, for the start of the service.
    @Volatile
    var last: JSONObject? = null

    /// The person sees the progress in the open app.
    fun open(context: Context) {
        if (service == null) keepOnly(context, emptySet())
    }

    /// `canStart` is true when the person leaves the app. Android refuses the service at a different time.
    fun show(context: Context, answer: JSONObject, canStart: Boolean) {
        val prints = prints(answer) ?: return
        if (prints.isEmpty()) {
            last = null
            service?.stopSelf()
            keepOnly(context, emptySet())
            return
        }
        last = answer
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, answer.optString("progressChannel"), NotificationManager.IMPORTANCE_LOW),
        )
        if (canStart && service == null) {
            try {
                ContextCompat.startForegroundService(context, Intent(context, ProgressService::class.java))
                return
            } catch (error: IllegalStateException) {
                logger.info("Android does not permit the service now")
            }
        }
        draw(context, prints)
    }

    /// nil when the server did not answer: the last progress stays.
    private fun prints(answer: JSONObject): List<JSONObject>? {
        if (!answer.optBoolean("isOn")) return emptyList()
        val printers = answer.optJSONArray("printers") ?: return null
        return (0 until printers.length()).map { printers.getJSONObject(it) }.filter { it.optBoolean("isActive") }
    }

    fun draw(context: Context, prints: List<JSONObject>) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val running = service
        prints.forEachIndexed { index, print ->
            val id = FIRST_ID + print.getInt("printer")
            val notification = notification(context, print, hasService = running != null)
            // The service has one notification of its own. The other prints have usual ones.
            if (index == 0 && running != null) running.hold(id, notification) else manager.notify(id, notification)
        }
        keepOnly(context, prints.map { FIRST_ID + it.getInt("printer") }.toSet())
    }

    /// Draws the last answer. false when there is no print.
    fun drawLast(context: Context): Boolean {
        val prints = last?.let { prints(it) }.orEmpty()
        if (prints.isNotEmpty()) draw(context, prints)
        return prints.isNotEmpty()
    }

    fun keepOnly(context: Context, ids: Set<Int>) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.activeNotifications.map { it.id to it.tag }
            .filter { (id, tag) -> tag == null && id >= FIRST_ID && id !in ids }
            .forEach { (id, _) -> manager.cancel(id) }
    }

    private fun notification(context: Context, print: JSONObject, hasService: Boolean): Notification {
        val progress = print.getInt("progress")
        val builder = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_message)
            .setContentTitle("$progress% · ${print.getString("title")}")
            .setContentText(print.getString("text"))
            // The short form of the notification has no text, only this line.
            .setSubText(print.getString("detail"))
            .setColor(ContextCompat.getColor(context, R.color.widget_accent))
            .setProgress(100, progress, false)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(Messages.open(context, print.getInt("printer")))
        print.optString("cover").takeIf { it.isNotEmpty() }?.let { BitmapFactory.decodeFile(it) }
            ?.let { builder.setLargeIcon(it) }
        val end = (print.optDouble("end", 0.0) * 1000).toLong()
        if (end > System.currentTimeMillis()) {
            // The system counts the time, so it is correct between two reads.
            builder.setWhen(end).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true)
        } else {
            builder.setShowWhen(false)
        }
        if (!hasService) builder.setTimeoutAfter(LIFE)
        return builder.build()
    }
}

/// Reads the printers while a print runs and the screen is on. It keeps no wake lock.
class ProgressService : Service() {
    private companion object {
        const val PAUSE = 30_000L
        const val SHORT_PAUSE = 5_000L
        const val MOST_SILENCE = 10 * 60 * 1000L
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val wake = Channel<Unit>(Channel.CONFLATED)
    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            wake.trySend(Unit)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        Progress.service = this
        ContextCompat.registerReceiver(
            this, screen, IntentFilter(Intent.ACTION_SCREEN_ON), ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Android stops an app whose service shows no notification.
        if (!Progress.drawLast(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        scope.launch { follow() }
        return START_NOT_STICKY
    }

    fun hold(id: Int, notification: Notification) {
        try {
            ServiceCompat.startForeground(
                this, id, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE,
            )
        } catch (error: IllegalStateException) {
            logger.info("Android ended the service")
            stopSelf()
        }
    }

    private suspend fun follow() {
        val power = getSystemService(PowerManager::class.java)
        var pause = SHORT_PAUSE
        var silentSince: Long? = null
        while (Progress.service === this) {
            withTimeoutOrNull(pause) { wake.receive() }
            if (!power.isInteractive) {
                // Nobody looks at the progress. The alarm after the expected end continues.
                wake.receive()
                silentSince = null
            }
            val answer = try {
                withTimeoutOrNull(25_000) { Messages.read(applicationContext) }
            } catch (error: org.json.JSONException) {
                null
            }
            if (answer?.has("printers") == true) {
                silentSince = null
                pause = PAUSE
                continue
            }
            val now = SystemClock.elapsedRealtime()
            val start = silentSince ?: now
            silentSince = start
            pause = if (now - start < PAUSE) SHORT_PAUSE else PAUSE
            if (now - start > MOST_SILENCE) {
                stopSelf()
                return
            }
        }
    }

    override fun onDestroy() {
        Progress.service = null
        scope.cancel()
        unregisterReceiver(screen)
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        Progress.keepOnly(this, emptySet())
        super.onDestroy()
    }
}
