package layerbay.ui

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.graphics.BitmapFactory
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import org.json.JSONObject

/// The printers on the home screen. The checks of `Messages` give it their answers.
class PrintersWidget : AppWidgetProvider() {
    companion object {
        private const val STORE = "widget"
        private const val ANSWER = "answer"
        private const val ROW_HEIGHT = 76
        private const val MOST_ROWS = 4

        private fun ids(context: Context): IntArray = AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, PrintersWidget::class.java))

        fun isUsed(context: Context): Boolean = ids(context).isNotEmpty()

        /// Saves the answer, because the process of the app can end before the next drawing.
        internal fun show(context: Context, answer: JSONObject) {
            val store = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            val hasPrinters = answer.has("printers")
            // A server without an answer changes nothing. A sign-out removes the printers.
            if (!hasPrinters && answer.optBoolean("isOn") && store.contains(ANSWER)) return
            if (!hasPrinters && !answer.has("note")) return
            store.edit().putString(ANSWER, answer.toString()).apply()
            draw(context, ids(context))
        }

        private fun draw(context: Context, ids: IntArray) {
            val text = context.getSharedPreferences(STORE, Context.MODE_PRIVATE).getString(ANSWER, null)
            val answer = text?.let { JSONObject(it) }
            val manager = AppWidgetManager.getInstance(context)
            for (id in ids) {
                manager.updateAppWidget(id, views(context, answer, manager.getAppWidgetOptions(id)))
            }
        }

        private fun views(context: Context, answer: JSONObject?, size: Bundle): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_printers)
            views.removeAllViews(R.id.widget_rows)
            val printers = answer?.optJSONArray("printers")
            val count = printers?.length() ?: 0
            views.setViewVisibility(R.id.widget_note, if (count == 0) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_time, if (count == 0) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.widget_time, answer?.optString("time").orEmpty())
            if (printers == null || count == 0) {
                val note = answer?.optString("note").orEmpty()
                views.setTextViewText(R.id.widget_note, note.ifEmpty { context.getString(R.string.widget_empty) })
                views.setOnClickPendingIntent(R.id.widget_root, Messages.open(context))
                return views
            }
            val height = size.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, ROW_HEIGHT * 2)
            val rows = ((height - 24) / ROW_HEIGHT).coerceIn(1, MOST_ROWS)
            for (index in 0 until minOf(rows, count)) {
                views.addView(R.id.widget_rows, row(context, printers.getJSONObject(index)))
            }
            return views
        }

        private fun row(context: Context, printer: JSONObject): RemoteViews {
            val row = RemoteViews(context.packageName, R.layout.widget_row)
            val progress = printer.getInt("progress")
            val isActive = printer.optBoolean("isActive")
            row.setTextViewText(R.id.row_title, printer.getString("title"))
            row.setTextViewText(R.id.row_percent, if (isActive) "$progress%" else "")
            row.setTextViewText(R.id.row_text, printer.getString("text"))
            row.setTextViewText(R.id.row_detail, printer.getString("detail"))
            val color = if (printer.optBoolean("needsUser")) R.color.widget_warning else R.color.widget_muted
            setColor(context, row, R.id.row_text, "setTextColor", color)
            row.setProgressBar(R.id.row_progress, 100, maxOf(progress, 0), false)
            row.setViewVisibility(R.id.row_progress, if (isActive) View.VISIBLE else View.GONE)
            val cover = printer.optString("cover").takeIf { it.isNotEmpty() }?.let { picture(it) }
            if (cover == null) {
                row.setImageViewResource(R.id.row_cover, R.drawable.ic_message)
                setColor(context, row, R.id.row_cover, "setColorFilter", R.color.widget_muted)
            } else {
                row.setImageViewBitmap(R.id.row_cover, cover)
            }
            row.setOnClickPendingIntent(R.id.row_root, Messages.open(context, printer.getInt("printer")))
            return row
        }

        /// From Android 12, the system selects the color again when the dark theme starts.
        private fun setColor(context: Context, row: RemoteViews, view: Int, method: String, color: Int) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                row.setColor(view, method, color)
            } else {
                row.setInt(view, method, ContextCompat.getColor(context, color))
            }
        }

        /// The system limits the memory of all pictures in a widget.
        private fun picture(path: String) = BitmapFactory.Options().run {
            inJustDecodeBounds = true
            BitmapFactory.decodeFile(path, this)
            inSampleSize = maxOf(1, maxOf(outWidth, outHeight) / 160)
            inJustDecodeBounds = false
            BitmapFactory.decodeFile(path, this)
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
