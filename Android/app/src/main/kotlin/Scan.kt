package layerbay.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.nfc.NfcAdapter
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.google.zxing.BarcodeFormat
import com.journeyapps.barcodescanner.BarcodeView
import com.journeyapps.barcodescanner.DefaultDecoderFactory

/// Reads the QR code of a label and the number of an NFC tag. `ScanView.swift` shows the result.
class ScanActivity : AppCompatActivity() {
    private lateinit var camera: BarcodeView
    private lateinit var hint: TextView
    private lateinit var reader: TextView
    private lateinit var settings: TextView
    private var isDone = false
    private var lastCode = ""
    private val words by lazy { LayerbayUIAppDelegate.shared.scanWords().split("\n") }
    private val nfc by lazy { NfcAdapter.getDefaultAdapter(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContentView(content())
        if (!hasCamera()) {
            requestPermissions(arrayOf(Manifest.permission.CAMERA), 1)
        }
    }

    override fun onResume() {
        super.onResume()
        showState()
        if (hasCamera()) {
            camera.resume()
        }
        // The number of a tag is open. The app does not read the content.
        nfc?.enableReaderMode(this, { tag ->
            val number = tag.id.joinToString("") { "%02X".format(it) }
            runOnUiThread { finishWith { LayerbayUIAppDelegate.shared.onTag(number) } }
        }, NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_V or NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK, null)
    }

    override fun onPause() {
        super.onPause()
        camera.pause()
        nfc?.disableReaderMode(this)
    }

    override fun onDestroy() {
        super.onDestroy()
        // Also after "Back" and after the system closed the screen.
        if (isFinishing && !isDone) {
            LayerbayUIAppDelegate.shared.onScanClosed()
        }
    }

    private fun hasCamera() = checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun finishWith(send: () -> Unit) {
        if (isDone) return
        isDone = true
        send()
        finish()
    }

    private fun read(code: String) {
        // The camera gives the same code many times each second.
        if (isDone || code == lastCode) return
        lastCode = code
        val problem = LayerbayUIAppDelegate.shared.onCode(code)
        if (problem.isEmpty()) {
            finishWith {}
        } else {
            hint.text = problem
            hint.announceForAccessibility(problem)
        }
    }

    private fun showState() {
        val listens = nfc?.isEnabled == true
        hint.text = if (!hasCamera()) words[6] else if (listens) words[3] else words[2]
        settings.visibility = if (hasCamera()) View.GONE else View.VISIBLE
        reader.visibility = if (nfc == null) View.GONE else View.VISIBLE
        reader.text = if (listens) words[4] else words[5]
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    private fun label(size: Float, color: Int) = TextView(this).apply {
        textSize = size
        setTextColor(color)
        gravity = Gravity.CENTER
    }

    private fun link(text: String, onTap: () -> Unit) = label(16f, getColor(R.color.widget_accent)).apply {
        this.text = text
        minHeight = dp(48)
        setTypeface(typeface, android.graphics.Typeface.BOLD)
        setOnClickListener { onTap() }
        accessibilityDelegate = object : View.AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(
                host: View, info: android.view.accessibility.AccessibilityNodeInfo,
            ) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.className = "android.widget.Button"
            }
        }
    }

    private fun content(): View {
        camera = BarcodeView(this)
        camera.decoderFactory = DefaultDecoderFactory(listOf(BarcodeFormat.QR_CODE))
        camera.decodeContinuous { read(it.text) }
        hint = label(16f, getColor(R.color.widget_text))
        reader = label(14f, getColor(R.color.widget_muted))
        settings = link(words[7]) {
            if (shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) {
                requestPermissions(arrayOf(Manifest.permission.CAMERA), 1)
            } else {
                startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                )
            }
        }
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                setColor(getColor(R.color.widget_base))
                val corner = dp(24).toFloat()
                cornerRadii = floatArrayOf(corner, corner, corner, corner, 0f, 0f, 0f, 0f)
            }
            for (view in listOf(hint, reader, settings, link(words[8]) { finish() })) {
                addView(view, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) })
            }
        }
        val title = label(16f, Color.WHITE).apply {
            text = words[0]
            background = GradientDrawable().apply {
                setColor(0xCC171B20.toInt())
                cornerRadius = dp(20).toFloat()
            }
            setPadding(dp(16), dp(10), dp(16), dp(10))
            ViewCompat.setAccessibilityHeading(this, true)
        }
        val close = ImageButton(this).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            contentDescription = words[1]
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(0xCC171B20.toInt())
            }
            setOnClickListener { finish() }
        }
        val bar = FrameLayout(this).apply {
            addView(close, FrameLayout.LayoutParams(dp(48), dp(48), Gravity.START or Gravity.CENTER_VERTICAL))
            addView(title, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.CENTER))
        }
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(bar, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(ScanFrame(this@ScanActivity), LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(panel, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        }
        ViewCompat.setOnApplyWindowInsetsListener(page) { _, insets ->
            val edges = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            bar.setPadding(dp(16) + edges.left, dp(8) + edges.top, dp(16) + edges.right, dp(8))
            panel.setPadding(dp(16) + edges.left, dp(16), dp(16) + edges.right, dp(8) + edges.bottom)
            insets
        }
        return FrameLayout(this).apply {
            setBackgroundColor(0xFF171B20.toInt())
            addView(camera, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            addView(page, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        }
    }
}

/// Four corners around the place for the code.
private class ScanFrame(context: android.content.Context) : View(context) {
    private val density = resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        style = Paint.Style.STROKE
        strokeWidth = 4 * density
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }

    override fun onDraw(canvas: Canvas) {
        val half = minOf(width * 0.32f, height * 0.4f, 150 * density)
        val arm = half * 0.35f
        for (x in listOf(-1, 1)) {
            for (y in listOf(-1, 1)) {
                canvas.drawPath(Path().apply {
                    moveTo(width / 2f + x * half, height / 2f + y * (half - arm))
                    lineTo(width / 2f + x * half, height / 2f + y * half)
                    lineTo(width / 2f + x * (half - arm), height / 2f + y * half)
                }, paint)
            }
        }
    }
}
