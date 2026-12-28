package com.harekrishn.atozpdf

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Log
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import com.google.ar.core.ArCoreApk
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private val vaultAlias = "scanfam_safe_vault_aes256"
    private val gcmTagBits = 128
    private val gcmIvBytes = 12

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.scanfam.inbox")
        ch.setMethodCallHandler { call, result ->
            if (call.method == "root") result.success(File(filesDir, "inbox").path) else result.notImplemented()
        }
        channel = ch
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.scanfam.privacy")
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecureScreen") {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.scanfam.vault")
            .setMethodCallHandler { call, result ->
                val data = call.argument<ByteArray>("data")
                if (data == null) {
                    result.error("invalid_args", "Missing data bytes", null)
                    return@setMethodCallHandler
                }
                try {
                    when (call.method) {
                        "encrypt" -> result.success(vaultEncrypt(data))
                        "decrypt" -> result.success(vaultDecrypt(data))
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("vault_error", e.message ?: "Vault operation failed", null)
                }
            }

        // Tells the app whether Google AR (ARCore) is ready on this phone. Phones without it use the flat-sheet Area.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.scanfam.ar").setMethodCallHandler { call, result ->
            if (call.method == "supported") {
                result.success(ArCoreApk.getInstance().checkAvailability(this) == ArCoreApk.Availability.SUPPORTED_INSTALLED)
            } else {
                result.notImplemented()
            }
        }
        importFrom(intent)
    }

    private fun getOrCreateVaultKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = ks.getEntry(vaultAlias, null) as? KeyStore.SecretKeyEntry
        if (existing != null) return existing.secretKey
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            vaultAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setRandomizedEncryptionRequired(true)
            .build()
        gen.init(spec)
        return gen.generateKey()
    }

    private fun vaultEncrypt(plaintext: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateVaultKey())
        val iv = cipher.iv
        val ciphertext = cipher.doFinal(plaintext)
        return iv + ciphertext
    }

    private fun vaultDecrypt(payload: ByteArray): ByteArray {
        require(payload.size > gcmIvBytes + (gcmTagBits / 8)) { "Encrypted payload too short" }
        val iv = payload.copyOfRange(0, gcmIvBytes)
        val ciphertext = payload.copyOfRange(gcmIvBytes, payload.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, getOrCreateVaultKey(), GCMParameterSpec(gcmTagBits, iv))
        return cipher.doFinal(ciphertext)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        importFrom(intent)
    }

    /** Copies files opened or shared with ScanFam into inbox/ImportQueue/<id>/, the same place the iPhone uses. */
    @Suppress("DEPRECATION")
    private fun importFrom(intent: Intent?) {
        if (intent == null) return
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.let { uris.add(it) }
            Intent.ACTION_SEND -> (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))?.let { uris.add(it) }
            Intent.ACTION_SEND_MULTIPLE ->
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.addAll(it) }
            else -> return
        }
        // Handled once: a screen turn or a return to the app must not import the same files again.
        setIntent(Intent(Intent.ACTION_MAIN))
        if (uris.isEmpty()) return
        Thread {
            val batch = File(File(filesDir, "inbox"), "ImportQueue/${UUID.randomUUID()}")
            batch.mkdirs()
            var n = 0
            for (uri in uris) {
                val ext = extensionOf(uri)
                if (ext == null) {
                    Log.w("ScanFam", "Skipped a shared file of an unsupported type: $uri")
                    continue
                }
                val name = String.format("%03d.%s", n, ext)
                try {
                    val part = File(batch, "$name.part")
                    contentResolver.openInputStream(uri)!!.use { input -> part.outputStream().use { input.copyTo(it) } }
                    part.renameTo(File(batch, name))
                    n++
                } catch (e: Exception) {
                    Log.e("ScanFam", "Could not copy a shared file: $uri", e)
                }
            }
            if (n == 0) batch.deleteRecursively()
            Handler(Looper.getMainLooper()).post { channel?.invokeMethod("inboxChanged", null) }
        }.start()
    }

    private fun extensionOf(uri: Uri): String? {
        val mime = (contentResolver.getType(uri) ?: "").lowercase()
        var name = ""
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) name = (it.getString(0) ?: "").lowercase()
            }
        } catch (_: Exception) {
        }
        if (name.isEmpty()) name = (uri.lastPathSegment ?: "").lowercase()
        return when {
            mime == "application/pdf" || name.endsWith(".pdf") -> "pdf"
            mime.contains("wordprocessingml.document") || name.endsWith(".docx") -> "docx"
            mime == "image/png" || name.endsWith(".png") -> "png"
            mime == "image/jpeg" || name.endsWith(".jpg") || name.endsWith(".jpeg") -> "jpg"
            else -> null
        }
    }
}
