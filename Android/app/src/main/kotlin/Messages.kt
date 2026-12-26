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
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import androidx.core.app.NotificationCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject

/// Starts a check of the printers without a screen, and shows its messages.
/// `AndroidMessages.swift` makes the texts and the time of the next check.
internal object Messages {
    const val PRINTER = "printer"
    /// The name of the button from `PrintNotice.Button`.
    const val STOP = "stop"
    private const val PRINTS = "prints"
    private const val JOB = 1
    private const val URGENT_JOB = 2
    private const val INTERVAL = 15 * 60 * 1000L

    /// The user sees each change in an open app.
    @Volatile
    var isVisible = false

    fun leave(context: Context) {
        val app = context.applicationContext
        CoroutineScope(Dispatchers.Default).launch {
            val answer = JSONObject(LayerbayUIAppDelegate.shared.onLeave())
            plan(app, answer)
            Progress.show(app, answer, canStart = true)
            PrintersWidget.show(app, answer)
        }
    }

    fun check(context: Context, onEnd: () -> Unit) {
        val app = context.applicationContext
        CoroutineScope(Dispatchers.Default).launch {
            try {
                // Android stops an app that keeps a broadcast for too long.
                if (!isVisible) withTimeoutOrNull(25_000) { read(app) }
            } catch (error: Exception) {
                logger.error("The check failed: ${error.javaClass.simpleName}")
            } finally {
                onEnd()
            }
        }
    }

    /// Asks the printers one time and shows the answer everywhere outside the app.
    suspend fun read(app: Context): JSONObject {
        val answer = JSONObject(LayerbayUIAppDelegate.shared.onCheck(PrintersWidget.isUsed(app)))
        removeOld(app, answer)
        if (!isVisible) show(app, answer)
        plan(app, answer)
        Progress.show(app, answer, canStart = false)
        PrintersWidget.show(app, answer)
        if (!isVisible) addPictures(app, answer)
        return answer
    }

    /// Opens the page of a printer, or only the app without a number.
    /// With an action, the app also asks about a stop. Android compares the action of two intents, but not the numbers.
    fun open(context: Context, printer: Int = 0, action: String? = null): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(action)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (printer != 0) intent.putExtra(PRINTER, printer)
        return PendingIntent.getActivity(
            context, printer, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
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
        if (!answer.optBoolean("isOn") && !PrintersWidget.isUsed(context)) {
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

    /// A message about a pause is wrong after the print continues.
    private fun removeOld(context: Context, answer: JSONObject) {
        val printers = answer.optJSONArray("printers") ?: return
        val manager = context.getSystemService(NotificationManager::class.java)
        for (index in 0 until printers.length()) {
            val printer = printers.getJSONObject(index)
            if (printer.optBoolean("isPrinting")) manager.cancel("printer", printer.getInt("printer"))
        }
    }

    /// The buttons that the printer permits now.
    fun addButtons(context: Context, printer: JSONObject?, builder: NotificationCompat.Builder) {
        val buttons = printer?.optJSONArray("buttons") ?: return
        val id = printer.getInt("printer")
        for (index in 0 until buttons.length()) {
            val button = buttons.getJSONObject(index)
            val name = button.getString("name")
            val intent = if (name == STOP) {
                open(context, id, STOP)
            } else {
                PendingIntent.getBroadcast(
                    context, id, Intent(context, ButtonReceiver::class.java).setAction(name).putExtra(PRINTER, id),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            }
            builder.addAction(0, button.getString("title"), intent)
        }
    }

    /// Does the command of a button. A command that works needs no message: the state changes.
    fun press(context: Context, name: String, printer: Int, onEnd: () -> Unit) {
        val app = context.applicationContext
        CoroutineScope(Dispatchers.Default).launch {
            try {
                val problem = withTimeoutOrNull(20_000) { LayerbayUIAppDelegate.shared.onButton(name, printer) }
                if (!problem.isNullOrEmpty()) {
                    val manager = app.getSystemService(NotificationManager::class.java)
                    val (title, text) = problem.split("\n", limit = 2)
                    val message = JSONObject().put("printer", printer).put("title", title).put("text", text)
                    // The channel exists, because a message or the progress had this button.
                    val channel = if (manager.getNotificationChannel(PRINTS) != null) PRINTS else Progress.CHANNEL
                    manager.notify("printer", printer, builder(app, channel, message, null).build())
                } else {
                    // The printer needs some seconds for its new state.
                    delay(3_000)
                    withTimeoutOrNull(5_000) { read(app) }
                }
            } catch (error: Exception) {
                logger.error("The button failed: ${error.javaClass.simpleName}")
            } finally {
                onEnd()
            }
        }
    }

    private fun builder(
        context: Context, channel: String, message: JSONObject, printer: JSONObject?,
    ): NotificationCompat.Builder {
        val text = message.getString("text")
        val builder = NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_message)
            .setContentTitle(message.getString("title"))
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setAutoCancel(true)
            .setContentIntent(open(context, message.getInt("printer")))
        addButtons(context, printer, builder)
        return builder
    }

    private fun printer(answer: JSONObject, id: Int): JSONObject? {
        val printers = answer.optJSONArray("printers") ?: return null
        return (0 until printers.length()).map { printers.getJSONObject(it) }.find { it.getInt("printer") == id }
    }

    private fun channel(answer: JSONObject) = if (answer.optBoolean("isQuiet")) "prints-quiet" else PRINTS

    /// The text comes first. A camera can need many seconds for its picture.
    private suspend fun addPictures(context: Context, answer: JSONObject) {
        val messages = answer.optJSONArray("messages") ?: return
        val manager = context.getSystemService(NotificationManager::class.java)
        for (index in 0 until messages.length()) {
            val message = messages.getJSONObject(index)
            val id = message.getInt("printer")
            val picture = BitmapFactory.decodeFile(LayerbayUIAppDelegate.shared.onCamera(id)) ?: continue
            // The person can remove the message during this time.
            if (manager.activeNotifications.none { it.tag == "printer" && it.id == id }) continue
            val text = message.getString("text")
            val notification = builder(context, channel(answer), message, printer(answer, id))
                .setLargeIcon(picture)
                .setStyle(
                    NotificationCompat.BigPictureStyle().bigPicture(picture).setSummaryText(text)
                        // The open message has the large picture, so it needs no small one.
                        .bigLargeIcon(null as Bitmap?),
                )
                .setOnlyAlertOnce(true)
                .build()
            manager.notify("printer", id, notification)
        }
    }

    private fun show(context: Context, answer: JSONObject) {
        val messages = answer.optJSONArray("messages") ?: return
        val manager = context.getSystemService(NotificationManager::class.java)
        val isQuiet = answer.optBoolean("isQuiet")
        val channel = channel(answer)
        if (messages.length() > 0) {
            val importance = if (isQuiet) NotificationManager.IMPORTANCE_LOW else NotificationManager.IMPORTANCE_HIGH
            manager.createNotificationChannel(NotificationChannel(channel, answer.optString("channel"), importance))
        }
        for (index in 0 until messages.length()) {
            val message = messages.getJSONObject(index)
            val printer = message.getInt("printer")
            // A new message about the same printer replaces the old one.
            manager.notify("printer", printer, builder(context, channel, message, printer(answer, printer)).build())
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

/// "Pause" or "Resume" in a message. The app does not open.
class ButtonReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val result = goAsync()
        Messages.press(context, intent.action.orEmpty(), intent.getIntExtra(Messages.PRINTER, 0)) { result.finish() }
    }
}

/// The alarm after the expected end of a print.
class CheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (Messages.startUrgentJob(context)) return
        val result = goAsync()
        Messages.check(context) { result.finish() }
    }
}
