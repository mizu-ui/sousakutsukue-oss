package jp.novelwork.mvp

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.provider.DocumentsContract
import android.util.Log
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest

/** Debug-only SAF boundary for the synthetic exchange probe. */
class ExchangeSafProbe : Activity() {
    private val limit = 64L * 1024 * 1024
    private val tag = "ExchangeSafProbe"
    companion object {
        private val inputSlot = Any()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) return
        val write = intent.getStringExtra("mode") == "write"
        if (write && !File(cacheDir, "exchange-out.zip").isFile) {
            complete("missing_internal_zip")
            return
        }
        val picker = Intent(if (write) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/zip")
        if (write) picker.putExtra(Intent.EXTRA_TITLE, "創作机・Android.zip")
        startActivityForResult(picker, if (write) 2 else 1)
    }

    @Deprecated("Debug probe uses the Android Activity result callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            complete("cancelled")
            return
        }
        if (uri.scheme != "content") {
            complete("unsupported_uri")
            return
        }
        Thread {
            val writing = requestCode == 2
            var staging: File? = null
            try {
                if (writing) {
                    val local = File(cacheDir, "exchange-out.zip")
                    val digest = local.inputStream().use { input ->
                        checkNotNull(contentResolver.openOutputStream(uri, "w")).use { output ->
                            transfer(input, output)
                        }
                    }
                    val readBack = checkNotNull(contentResolver.openInputStream(uri)).use {
                        transfer(it, null)
                    }
                    check(digest == readBack) { "SAF output mismatch" }
                    File(cacheDir, "exchange-saf-written").writeText(digest)
                    complete("write_ok $digest")
                } else {
                    val pending = File.createTempFile("exchange-in-", ".part", cacheDir)
                    staging = pending
                    val digest = checkNotNull(contentResolver.openInputStream(uri)).use { input ->
                        pending.outputStream().use { transfer(input, it) }
                    }
                    val ready = File(cacheDir, "exchange-in.zip")
                    synchronized(inputSlot) {
                        check(!ready.exists() && pending.renameTo(ready)) { "input slot occupied" }
                    }
                    complete("read_ok $digest")
                }
            } catch (error: Exception) {
                val cleaned = !writing || runCatching {
                    DocumentsContract.deleteDocument(contentResolver, uri)
                }.getOrDefault(false)
                complete("io_failed ${error.javaClass.simpleName} cleaned=$cleaned")
            } finally {
                staging?.delete()
            }
        }.start()
    }

    private fun transfer(input: InputStream, output: OutputStream?): String {
        val checksum = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(64 * 1024)
        var size = 0L
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            size += count
            check(size <= limit) { "ZIP exceeds limit" }
            output?.write(buffer, 0, count)
            checksum.update(buffer, 0, count)
        }
        output?.flush()
        return checksum.digest().joinToString("") { "%02x".format(it.toInt() and 255) }
    }

    private fun complete(result: String) {
        Log.i(tag, result)
        runOnUiThread { finish() }
    }
}
