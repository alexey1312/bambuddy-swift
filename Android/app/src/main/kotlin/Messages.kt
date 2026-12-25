package layerbay.ui

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject

/// Starts a check of the printers without a screen, and shows its messages.
/// `AndroidMessages.swift` makes the texts and the time of the next check.
internal object Messages {
    const val PRINTER = "printer"
    private const val JOB = 1
    private const val URGENT_JOB = 2
    private const val INTERVAL = 15 * 60 * 1000L

    /// The user sees each change in an open app.
    @Volatile
    var isVisible = false

    fun leave(context: Context) {
        val app = context.applicationContext
        CoroutineScope(Dispatchers.Default).launch {
            plan(app, JSONObject(LayerbayUIAppDelegate.shared.onLeave()))
        }
    }

    fun check(context: Context, onEnd: () -> Unit) {
        val app = context.applicationContext
        CoroutineScope(Dispatchers.Default).launch {
            try {
                // Android stops an app that keeps a broadcast for too long.
                val text = if (isVisible) null else withTimeoutOrNull(25_000) { LayerbayUIAppDelegate.shared.onCheck() }
                if (text != null) {
                    val answer = JSONObject(text)
                    show(app, answer)
                    plan(app, answer)
                }
            } catch (error: Exception) {
                logger.error("The check failed: ${error.javaClass.simpleName}")
            } finally {
                onEnd()
            }
        }
    }

    /// An alarm has no network while the phone sleeps. An urgent job has it, but only since Android 12.
    /// false when the system does not accept the job.
    fun startUrgentJob(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
        val job = JobInfo.Builder(URGENT_JOB, ComponentName(context, CheckService::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setExpedited(true)
            .build()
        return context.getSystemService(JobScheduler::class.java).schedule(job) == JobScheduler.RESULT_SUCCESS
    }

    private fun plan(context: Context, answer: JSONObject) {
        val jobs = context.getSystemService(JobScheduler::class.java)
        val alarms = context.getSystemService(AlarmManager::class.java)
        val alarm = PendingIntent.getBroadcast(
            context, 0, Intent(context, CheckReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (!answer.optBoolean("isOn")) {
            jobs.cancel(JOB)
            jobs.cancel(URGENT_JOB)
            alarms.cancel(alarm)
            return
        }
        // A second schedule call starts the interval again, so keep the job that runs.
        if (jobs.getPendingJob(JOB) == null) {
            jobs.schedule(
                JobInfo.Builder(JOB, ComponentName(context, CheckService::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPeriodic(INTERVAL)
                    .setPersisted(true)
                    .build(),
            )
        }
        val next = (answer.optDouble("next", 0.0) * 1000).toLong()
        if (next > 0) {
            // This alarm also comes while the phone sleeps. It needs no permission, because it is not exact.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
        }
    }

    private fun show(context: Context, answer: JSONObject) {
        val messages = answer.optJSONArray("messages") ?: return
        val manager = context.getSystemService(NotificationManager::class.java)
        val isQuiet = answer.optBoolean("isQuiet")
        val channel = if (isQuiet) "prints-quiet" else "prints"
        if (messages.length() > 0) {
            val importance = if (isQuiet) NotificationManager.IMPORTANCE_LOW else NotificationManager.IMPORTANCE_HIGH
            manager.createNotificationChannel(NotificationChannel(channel, answer.optString("channel"), importance))
        }
        for (index in 0 until messages.length()) {
            val message = messages.getJSONObject(index)
            val printer = message.getInt("printer")
            val intent = Intent(context, MainActivity::class.java)
                .putExtra(PRINTER, printer)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val text = message.getString("text")
            val notification = NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_message)
                .setContentTitle(message.getString("title"))
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setCategory(NotificationCompat.CATEGORY_STATUS)
                .setAutoCancel(true)
                .setContentIntent(
                    PendingIntent.getActivity(
                        context, printer, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
                .build()
            // A new message about the same printer replaces the old one.
            manager.notify("printer", printer, notification)
        }
    }
}

/// The system starts this each 15 minutes, or later while the phone sleeps.
class CheckService : JobService() {
    override fun onStartJob(parameters: JobParameters): Boolean {
        Messages.check(this) { jobFinished(parameters, false) }
        return true
    }

    override fun onStopJob(parameters: JobParameters): Boolean = false
}

/// The alarm after the expected end of a print.
class CheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (Messages.startUrgentJob(context)) return
        val result = goAsync()
        Messages.check(context) { result.finish() }
    }
}
