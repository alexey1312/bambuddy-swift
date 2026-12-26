package layerbay.ui

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import org.json.JSONObject

/// The printers on the home screen. The checks of `Messages` give it their answers.
class PrintersWidget : AppWidgetProvider() {
    /// The smallest size of each form, in dp. The system selects the form that fits.
    /// `rows` is the number of complete rows. More printers get short rows without a bar.
    private enum class Form(val width: Float, val height: Float, val rows: Int) {
        SMALL(100f, 100f, 1),
        STRIP(180f, 40f, 1),
        WIDE(180f, 148f, 2),
        HIGH(180f, 214f, 3),
        TALL(180f, 284f, 4),
    }

    companion object {
        private const val STORE = "widget"
        private const val ANSWER = "answer"
        private const val SILENT = "isSilent"
        private const val MOST_ROWS = 4
        /// One answer that did not come is not important.
        private const val SILENT_AGE = 5 * 60 * 1000L
        /// The regular check comes each 15 minutes, and later while the phone sleeps.
        private const val MOST_AGE = 45 * 60 * 1000L

        private fun ids(context: Context): IntArray = AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, PrintersWidget::class.java))

        fun isUsed(context: Context): Boolean = ids(context).isNotEmpty()

        /// Saves the answer, because the process of the app can end before the next drawing.
        internal fun show(context: Context, answer: JSONObject) {
            val store = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            // A sign-out removes the printers. A server without an answer leaves them.
            val isSilent = !answer.has("printers") && answer.optBoolean("isOn") && store.contains(ANSWER)
            if (isSilent || (!answer.has("printers") && !answer.has("note"))) {
                store.edit().putBoolean(SILENT, true).apply()
            } else {
                store.edit().putString(ANSWER, answer.toString()).putBoolean(SILENT, false).apply()
            }
            draw(context, ids(context))
        }

        private fun draw(context: Context, ids: IntArray) {
            if (ids.isEmpty()) return
            val store = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            val answer = store.getString(ANSWER, null)?.let { JSONObject(it) }
            val age = System.currentTimeMillis() - ((answer?.optDouble("readAt", 0.0) ?: 0.0) * 1000).toLong()
            val isOld = age > if (store.getBoolean(SILENT, false)) SILENT_AGE else MOST_AGE
            val drawing = Drawing(context, answer, isOld)
            val manager = AppWidgetManager.getInstance(context)
            for (id in ids) manager.updateAppWidget(id, drawing.views(manager.getAppWidgetOptions(id)))
        }
    }

    /// One look at the printers in the form for each size. All forms use the same pictures.
    private class Drawing(val context: Context, val answer: JSONObject?, val isOld: Boolean) {
        private val printers = answer?.optJSONArray("printers")?.let { list ->
            (0 until minOf(list.length(), MOST_ROWS)).map { list.getJSONObject(it) }
        }.orEmpty()
        private val covers = printers.map { PrintedCover.load(it, side = 192) }

        fun views(options: Bundle): RemoteViews {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                return RemoteViews(Form.entries.associate { SizeF(it.width, it.height) to views(it) })
            }
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 250)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 160)
            return views(Form.entries.lastOrNull { it.width <= width && it.height <= height } ?: Form.STRIP)
        }

        private fun views(form: Form): RemoteViews {
            val root = RemoteViews(context.packageName, R.layout.widget_printers)
            root.removeAllViews(R.id.widget_rows)
            root.setViewVisibility(R.id.widget_note, if (printers.isEmpty()) View.VISIBLE else View.GONE)
            if (printers.isEmpty()) {
                val note = answer?.optString("note").orEmpty()
                root.setTextViewText(R.id.widget_note, note.ifEmpty { context.getString(R.string.widget_empty) })
                root.setOnClickPendingIntent(R.id.widget_root, Messages.open(context))
                return root
            }
            val isLarge = printers.size == 1 && form.height >= Form.WIDE.height
            val (layout, count) = when {
                form == Form.SMALL -> R.layout.widget_small to 1
                form == Form.STRIP -> R.layout.widget_row to 1
                isLarge -> R.layout.widget_large to 1
                printers.size > form.rows -> R.layout.widget_short to MOST_ROWS
                else -> R.layout.widget_row to MOST_ROWS
            }
            for (index in printers.indices.take(count)) root.addView(R.id.widget_rows, row(layout, index))
            return root
        }

        /// All layouts of a row have the same names of views.
        private fun row(layout: Int, index: Int): RemoteViews {
            val printer = printers[index]
            val row = RemoteViews(context.packageName, layout)
            val progress = printer.getInt("progress")
            val isActive = printer.optBoolean("isActive")
            row.setTextViewText(R.id.row_title, printer.getString("name"))
            row.setTextViewText(R.id.row_percent, if (isActive) "$progress%" else "")
            row.setTextViewText(R.id.row_text, if (isOld) answer?.optString("time") else printer.getString("text"))
            row.setTextViewText(R.id.row_detail, printer.optString("job"))
            val isWarning = printer.optBoolean("needsUser") && !isOld
            setColor(row, R.id.row_text, "setTextColor", if (isWarning) R.color.widget_warning else R.color.widget_muted)
            if (layout != R.layout.widget_short) {
                // The color of a bar can change only since Android 12, so there are two bars.
                row.setProgressBar(R.id.row_progress, 100, maxOf(progress, 0), false)
                row.setProgressBar(R.id.row_progress_old, 100, maxOf(progress, 0), false)
                row.setViewVisibility(R.id.row_progress, if (isActive && !isOld) View.VISIBLE else View.GONE)
                row.setViewVisibility(R.id.row_progress_old, if (isActive && isOld) View.VISIBLE else View.GONE)
            }
            val cover = covers[index]
            if (cover == null) {
                row.setImageViewResource(R.id.row_cover, R.drawable.ic_message)
                setColor(row, R.id.row_cover, "setColorFilter", R.color.widget_muted)
            } else {
                row.setImageViewBitmap(R.id.row_cover, cover)
            }
            row.setOnClickPendingIntent(R.id.row_root, Messages.open(context, printer.getInt("printer")))
            return row
        }

        /// From Android 12, the system selects the color again when the dark theme starts.
        private fun setColor(row: RemoteViews, view: Int, method: String, color: Int) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                row.setColor(view, method, color)
            } else {
                row.setInt(view, method, ContextCompat.getColor(context, color))
            }
        }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, ids)
        val result = goAsync()
        Messages.check(context) { result.finish() }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, size: Bundle) {
        draw(context, intArrayOf(id))
    }
}
