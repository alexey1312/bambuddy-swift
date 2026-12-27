package layerbay.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import org.json.JSONObject

/// The picture of a print outside the app. It has color up to the last layer.
/// Skip puts each view of the app in this package too, so the name must not be the name of a view.
internal object PrintedCover {
    fun load(printer: JSONObject, side: Int): Bitmap? {
        val path = printer.optString("cover").ifEmpty { return null }
        val options = BitmapFactory.Options()
        options.inJustDecodeBounds = true
        BitmapFactory.decodeFile(path, options)
        // The system limits the memory of all pictures in a widget.
        options.inSampleSize = maxOf(1, maxOf(options.outWidth, options.outHeight) / side)
        options.inJustDecodeBounds = false
        val picture = BitmapFactory.decodeFile(path, options) ?: return null
        val progress = printer.optInt("progress", 100)
        return if (progress in 0..99) printed(picture, progress) else picture
    }

    private fun printed(picture: Bitmap, progress: Int): Bitmap {
        val rows = modelRows(picture) ?: return picture
        val result = Bitmap.createBitmap(picture.width, picture.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)
        val gray = Paint()
        gray.colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) })
        gray.alpha = 90
        canvas.drawBitmap(picture, 0f, 0f, gray)
        val height = rows.last - rows.first + 1
        canvas.clipRect(0, rows.last + 1 - height * progress / 100, picture.width, picture.height)
        canvas.drawBitmap(picture, 0f, 0f, null)
        return result
    }

    /// The model does not fill the picture, so the first layer is above the lower edge.
    private fun modelRows(picture: Bitmap): IntRange? {
        val line = IntArray(picture.width)
        fun hasModel(row: Int): Boolean {
            picture.getPixels(line, 0, picture.width, 0, row, picture.width, 1)
            return line.any { Color.alpha(it) > 24 }
        }
        val first = (0 until picture.height).firstOrNull { hasModel(it) } ?: return null
        val last = (picture.height - 1 downTo first).first { hasModel(it) }
        return first..last
    }
}
