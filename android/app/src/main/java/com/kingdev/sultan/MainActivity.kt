package com.kingdev.sultan

import android.Manifest
import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintManager
import android.provider.MediaStore
import android.webkit.GeolocationPermissions
import android.webkit.JavascriptInterface
import android.webkit.PermissionRequest
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.OnBackPressedCallback
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.google.firebase.messaging.FirebaseMessaging
import java.io.File

class MainActivity : AppCompatActivity() {

    companion object {
        const val HOST = "sultan-cosmetics-756ce.web.app"
        const val ORIGIN = "https://$HOST"
        const val START_URL = "$ORIGIN/?source=app"
        const val EXTRA_LINK = "link"
        private const val PREFS = "sultan"
        private const val KEY_ASKED = "notif_asked"

        fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    }

    private lateinit var web: WebView
    private var fileCallback: ValueCallback<Array<Uri>>? = null
    private var geoCallback: GeolocationPermissions.Callback? = null
    private var geoOrigin: String? = null

    private val fileChooser = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { res ->
        fileCallback?.onReceiveValue(pickedUris(res.resultCode, res.data))
        fileCallback = null
    }

    private var photoUri: Uri? = null
    private var pendingChooser: Intent? = null
    private var webCamRequest: PermissionRequest? = null

    private val takePhoto = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { res ->
        val uri = photoUri
        fileCallback?.onReceiveValue(if (res.resultCode == RESULT_OK && uri != null) arrayOf(uri) else null)
        fileCallback = null
        photoUri = null
    }

    // Asked for either by a "take a photo" button or by the page's live barcode scanner.
    private val cameraPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        webCamRequest?.let { r ->
            if (ok) r.grant(arrayOf(PermissionRequest.RESOURCE_VIDEO_CAPTURE)) else r.deny()
        }
        webCamRequest = null
        pendingChooser?.let { gallery ->
            pendingChooser = null
            if (!(ok && openCamera())) openChooser(gallery)
        }
    }

    private val notifPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { _ ->
        sendPermissionToPage()
    }

    private val geoPermission = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { r ->
        val ok = r.values.any { it }
        geoCallback?.invoke(geoOrigin, ok, false)
        geoCallback = null
    }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        web = WebView(this)
        // Padding on a WebView itself doesn't shrink its viewport, so the keyboard would cover
        // the page. Pad a container instead so the WebView really resizes above the keyboard.
        val root = android.widget.FrameLayout(this)
        root.addView(web, android.widget.FrameLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT, android.view.ViewGroup.LayoutParams.MATCH_PARENT))
        setContentView(root)

        ViewCompat.setOnApplyWindowInsetsListener(root) { v, insets ->
            val b = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.ime())
            v.setPadding(b.left, b.top, b.right, b.bottom)
            WindowInsetsCompat.CONSUMED
        }

        with(web.settings) {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            mediaPlaybackRequiresUserGesture = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setSupportMultipleWindows(false)
            javaScriptCanOpenWindowsAutomatically = true
            setGeolocationEnabled(true)
            userAgentString = "$userAgentString SultanApp/1.4 (Android)"
        }

        web.addJavascriptInterface(Bridge(), "SultanNative")
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            WebViewCompat.addDocumentStartJavaScript(web, PushShim.JS, setOf(ORIGIN))
        }

        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
                handleUrl(request.url)

            override fun onPageStarted(view: WebView, url: String?, favicon: android.graphics.Bitmap?) {
                if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT) &&
                    url != null && Uri.parse(url).host == HOST) {
                    view.evaluateJavascript(PushShim.JS, null)
                }
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) {
                    view.loadDataWithBaseURL(
                        null, OFFLINE_HTML.replace("__URL__", request.url.toString()),
                        "text/html", "utf-8", null
                    )
                }
            }
        }

        web.webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(
                view: WebView, callback: ValueCallback<Array<Uri>>, params: FileChooserParams
            ): Boolean {
                fileCallback?.onReceiveValue(null)
                fileCallback = callback
                val gallery = params.createIntent()
                // createIntent() ignores <input capture>, so "take a photo" used to open the gallery.
                if (params.isCaptureEnabled) {
                    if (hasCamera()) {
                        if (openCamera()) return true
                    } else {
                        pendingChooser = gallery
                        cameraPermission.launch(Manifest.permission.CAMERA)
                        return true
                    }
                }
                return openChooser(gallery)
            }

            override fun onPermissionRequest(request: PermissionRequest) {
                val ours = request.origin.host == HOST &&
                    request.resources.contains(PermissionRequest.RESOURCE_VIDEO_CAPTURE)
                when {
                    !ours -> request.deny()
                    hasCamera() -> request.grant(arrayOf(PermissionRequest.RESOURCE_VIDEO_CAPTURE))
                    else -> {
                        webCamRequest?.deny()
                        webCamRequest = request
                        cameraPermission.launch(Manifest.permission.CAMERA)
                    }
                }
            }

            override fun onGeolocationPermissionsShowPrompt(origin: String, callback: GeolocationPermissions.Callback) {
                val fine = ContextCompat.checkSelfPermission(this@MainActivity, Manifest.permission.ACCESS_FINE_LOCATION)
                val coarse = ContextCompat.checkSelfPermission(this@MainActivity, Manifest.permission.ACCESS_COARSE_LOCATION)
                if (fine == PackageManager.PERMISSION_GRANTED || coarse == PackageManager.PERMISSION_GRANTED) {
                    callback.invoke(origin, true, false)
                } else {
                    geoCallback = callback; geoOrigin = origin
                    geoPermission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
                }
            }
        }

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (web.canGoBack()) web.goBack() else finish()
            }
        })

        PushService.ensureChannel(this)
        FirebaseMessaging.getInstance().token.addOnSuccessListener { PushService.saveToken(this, it) }

        if (savedInstanceState != null) web.restoreState(savedInstanceState)
        else web.loadUrl(linkToUrl(intent?.getStringExtra(EXTRA_LINK)))
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(EXTRA_LINK)?.let { web.loadUrl(linkToUrl(it)) }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        web.saveState(outState)
    }

    override fun onResume() {
        super.onResume()
        if (::web.isInitialized) sendPermissionToPage()
    }

    // FileChooserParams.parseResult() only reads intent.data, but when several files can be
    // picked Android returns them in clipData, so every multi-photo pick came back empty.
    private fun pickedUris(resultCode: Int, data: Intent?): Array<Uri>? {
        if (resultCode != RESULT_OK || data == null) return null
        val clip = data.clipData
        if (clip != null && clip.itemCount > 0) {
            val uris = (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
            if (uris.isNotEmpty()) return uris.toTypedArray()
        }
        return data.data?.let { arrayOf(it) }
    }

    private fun hasCamera() = ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
        PackageManager.PERMISSION_GRANTED

    private fun openChooser(intent: Intent): Boolean = try {
        fileChooser.launch(intent); true
    } catch (e: ActivityNotFoundException) {
        fileCallback?.onReceiveValue(null)
        fileCallback = null
        true
    }

    private fun openCamera(): Boolean = try {
        val dir = File(cacheDir, "camera").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val uri = FileProvider.getUriForFile(this, "$packageName.files", File(dir, "photo_${System.currentTimeMillis()}.jpg"))
        photoUri = uri
        takePhoto.launch(
            Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                .putExtra(MediaStore.EXTRA_OUTPUT, uri)
                .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        )
        true
    } catch (e: Exception) {
        photoUri = null
        false
    }

    private fun linkToUrl(link: String?): String {
        if (link.isNullOrBlank() || link == "/") return START_URL
        return if (link.startsWith("http")) link else ORIGIN + (if (link.startsWith("/")) link else "/$link")
    }

    private fun handleUrl(uri: Uri): Boolean {
        val scheme = uri.scheme ?: return false
        if ((scheme == "https" || scheme == "http") &&
            (uri.host == HOST || uri.host == "sultan-cosmetics-756ce.firebaseapp.com")) return false
        return try {
            val i = if (scheme == "intent") Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME)
            else Intent(Intent.ACTION_VIEW, uri)
            i.addCategory(Intent.CATEGORY_BROWSABLE)
            startActivity(i); true
        } catch (e: Exception) {
            if (scheme == "intent") {
                runCatching {
                    Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME).getStringExtra("browser_fallback_url")
                }.getOrNull()?.let { web.loadUrl(it) }
            }
            true
        }
    }

    private fun permissionState(): String {
        val enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
        if (Build.VERSION.SDK_INT < 33) return if (enabled) "granted" else "denied"
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED && enabled) return "granted"
        return if (prefs(this).getBoolean(KEY_ASKED, false)) "denied" else "default"
    }

    private fun sendPermissionToPage() {
        web.evaluateJavascript("window.__sultanPerm&&window.__sultanPerm('${permissionState()}')", null)
    }

    inner class Bridge {
        @JavascriptInterface
        fun permission(): String = permissionState()

        @JavascriptInterface
        fun getToken(): String = PushService.token(this@MainActivity) ?: ""

        @JavascriptInterface
        fun requestPermission() {
            runOnUiThread {
                if (Build.VERSION.SDK_INT >= 33 && permissionState() != "granted") {
                    prefs(this@MainActivity).edit().putBoolean(KEY_ASKED, true).apply()
                    notifPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
                } else sendPermissionToPage()
            }
        }

        // The page's print button calls this when window.print() alone wouldn't do
        // anything (Android's WebView has no built-in handler for it). We use
        // Android's own print system (same screen you'd get printing any webpage)
        // to render the invoice/report currently shown in the WebView.
        @JavascriptInterface
        fun print() {
            runOnUiThread { printWebView() }
        }
    }

    private fun printWebView() {
        val printManager = getSystemService(Context.PRINT_SERVICE) as? PrintManager ?: return
        val jobName = "${getString(R.string.app_name)} - ${web.title ?: "Invoice"}"
        val adapter: PrintDocumentAdapter = web.createPrintDocumentAdapter(jobName)
        printManager.print(jobName, adapter, PrintAttributes.Builder().build())
    }
}

private const val OFFLINE_HTML = """<!doctype html><html dir="rtl" lang="ar"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="font-family:sans-serif;text-align:center;padding:60px 24px;color:#2A1520">
<div style="font-size:48px">📶</div><h2>ماكو اتصال بالإنترنت</h2>
<p style="color:#8B7280">تأكد من الإنترنت وارجع حاول</p>
<button onclick="location.href='__URL__'" style="background:#F7A6C3;border:0;border-radius:12px;padding:12px 28px;font-size:17px">حاول مرة ثانية</button>
</body></html>"""
