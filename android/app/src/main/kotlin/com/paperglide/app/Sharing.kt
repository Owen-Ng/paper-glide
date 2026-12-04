package com.paperglide.app

import android.app.Activity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.LabeledIntent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import com.paperglide.core.ShareCard
import com.paperglide.core.ShareMessage
import com.paperglide.core.ShareOffer
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object Sharing {
    const val SAVED = "Image saved"
    const val FAILED = "Couldn't save image"
    @Volatile var lastScore: Int = 0
    @Volatile var lastIntent: Intent? = null

    fun offer(context: Context, score: Int, username: String?): ShareOffer {
        val copy = ShareCard.copy(score, username)
        if (ShareGate.blocked()) return ShareOffer.Text(copy.caption)
        val bitmap = ShareCards.render(copy) ?: return ShareOffer.Text(copy.caption)
        val png = ShareCards.png(bitmap)
        bitmap.recycle()
        if (png.isEmpty()) return ShareOffer.Text(copy.caption)
        return ShareOffer.Card(png, copy.caption)
    }

    fun intent(context: Context, score: Int, username: String?): Intent {
        val built = offer(context, score, username)
        val caption = when (built) {
            is ShareOffer.Card -> built.caption
            is ShareOffer.Text -> built.caption
        }
        if (built is ShareOffer.Text) {
            return Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, caption)
                putExtra(Intent.EXTRA_SUBJECT, ShareMessage.subject)
            }.also { lastIntent = it }
        }
        lastScore = score
        val png = (built as ShareOffer.Card).png
        val dir = File(context.cacheDir, "share").apply { mkdirs() }
        val file = File(dir, "paperglide_share.png")
        FileOutputStream(file).use { it.write(png) }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_TEXT, caption)
            putExtra(Intent.EXTRA_SUBJECT, ShareMessage.subject)
            clipData = android.content.ClipData.newUri(context.contentResolver, ShareMessage.subject, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val chooser = Intent.createChooser(send, ShareMessage.subject).apply {
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (Build.VERSION.SDK_INT >= 34) {
            val pending = PendingIntent.getBroadcast(
                context,
                0,
                Intent(context, SaveImageReceiver::class.java).setData(uri),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val action = android.service.chooser.ChooserAction.Builder(
                android.graphics.drawable.Icon.createWithResource(context, R.drawable.ic_share),
                context.getString(R.string.save_image),
                pending,
            ).build()
            chooser.putExtra(Intent.EXTRA_CHOOSER_CUSTOM_ACTIONS, arrayOf(action))
        } else {
            val save = Intent(context, SaveImageActivity::class.java).apply {
                action = Intent.ACTION_SEND
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra("score", score)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val labeled = LabeledIntent(save, context.packageName, R.string.save_image, R.drawable.ic_share)
            chooser.putExtra(Intent.EXTRA_INITIAL_INTENTS, arrayOf<Intent>(labeled))
        }
        lastIntent = chooser
        return chooser
    }

    @Volatile var lastError: String? = null
    @Volatile var lastSavedPath: String? = null
    var pendingBanner by mutableStateOf<String?>(null)
    const val RELATIVE_DIR = "Pictures/Paper Glide"

    fun pictureFile(score: Int, stamp: String): File {
        val name = "paperglide_${score}_$stamp.png"
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "Paper Glide")
        return File(dir, name)
    }

    /** Writes only to Pictures/Paper Glide. Returns false when that path cannot be proven. */
    fun save(context: Context, png: ByteArray, score: Int): Boolean {
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        val file = pictureFile(score, stamp)
        return try {
            lastError = null
            lastSavedPath = null
            if (Build.VERSION.SDK_INT <= 28 &&
                context.checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) != android.content.pm.PackageManager.PERMISSION_GRANTED
            ) {
                lastError = "permission"
                return false
            }
            if (Build.VERSION.SDK_INT >= 29) {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, file.name)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(MediaStore.Images.Media.RELATIVE_PATH, RELATIVE_DIR)
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = context.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: run {
                        lastError = "MediaStore insert returned null"
                        return false
                    }
                context.contentResolver.openOutputStream(uri)?.use { it.write(png) } ?: run {
                    lastError = "MediaStore openOutputStream returned null"
                    return false
                }
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                context.contentResolver.update(uri, values, null, null)
                if (!file.exists()) {
                    lastError = "saved uri $uri but ${file.absolutePath} is missing"
                    return false
                }
            } else {
                val dir = file.parentFile ?: return false
                if (!dir.exists() && !dir.mkdirs()) {
                    lastError = "mkdirs failed for ${dir.absolutePath}"
                    return false
                }
                FileOutputStream(file).use { it.write(png) }
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, file.name)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    @Suppress("DEPRECATION")
                    put(MediaStore.Images.Media.DATA, file.absolutePath)
                }
                context.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                context.sendBroadcast(Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE, Uri.fromFile(file)))
            }
            if (!file.exists()) {
                lastError = "file missing after save: ${file.absolutePath}"
                return false
            }
            lastSavedPath = file.absolutePath
            true
        } catch (error: Exception) {
            lastError = error.toString()
            false
        }
    }

    fun readUri(context: Context, uri: Uri): ByteArray? = try {
        context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
    } catch (_: Exception) {
        null
    }
}

class SaveImageActivity : Activity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT <= 28 &&
            checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(android.Manifest.permission.WRITE_EXTERNAL_STORAGE), 1)
            return
        }
        finishSave()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (grantResults.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED) finishSave()
        else {
            Sharing.pendingBanner = Sharing.FAILED
            android.widget.Toast.makeText(this, Sharing.FAILED, android.widget.Toast.LENGTH_SHORT).show()
            finish()
        }
    }

    private fun finishSave() {
        val uri = streamUri(intent)
        val score = intent.getIntExtra("score", Sharing.lastScore)
        val png = uri?.let { Sharing.readUri(this, it) }
        val ok = png != null && Sharing.save(this, png, score)
        val message = if (ok) Sharing.SAVED else Sharing.FAILED
        Sharing.pendingBanner = message
        android.widget.Toast.makeText(this, message, android.widget.Toast.LENGTH_SHORT).show()
        finish()
    }
}

class SaveImageReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val uri = intent.data
        val png = uri?.let { Sharing.readUri(context, it) }
        val ok = png != null && Sharing.save(context, png, Sharing.lastScore)
        android.widget.Toast.makeText(context, if (ok) Sharing.SAVED else Sharing.FAILED, android.widget.Toast.LENGTH_SHORT).show()
    }
}

private fun streamUri(intent: Intent): Uri? {
    val extra = if (Build.VERSION.SDK_INT >= 33) {
        intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
    } else {
        @Suppress("DEPRECATION")
        intent.getParcelableExtra(Intent.EXTRA_STREAM)
    }
    return extra ?: intent.data
}
