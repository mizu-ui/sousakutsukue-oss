package jp.novelwork.mvp

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest

/** The picker grant is temporary. SQLite receives only an app-local file. */
internal class SafFileTransfer(private val activity: Activity, messenger: BinaryMessenger) {
    private data class Request(
        val local: File,
        val limit: Long?,
        val name: String?,
        val mime: String,
        val reply: MethodChannel.Result,
    )

    private var pending: Request? = null

    init {
        MethodChannel(messenger, "jp.novelwork.mvp/saf_files").setMethodCallHandler { call, reply ->
            if (call.method == "applicationId") {
                reply.success(activity.packageName)
                return@setMethodCallHandler
            }
            val send = when (call.method) {
                "receive" -> false
                "send" -> true
                else -> {
                    reply.notImplemented()
                    return@setMethodCallHandler
                }
            }
            if (pending != null) {
                reply.error("saf_busy", null, null)
                return@setMethodCallHandler
            }
            try {
                val scratch = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                val cache = activity.cacheDir.canonicalFile
                val stage = scratch.parentFile
                require(stage?.parentFile == cache && stage.name.startsWith("saf-"))
                require(if (send) scratch.isFile else !scratch.exists())
                val zip = call.argument<Boolean>("zip") == true
                val name = if (send) requireNotNull(call.argument<String>("name")) else null
                val mime = if (zip) "application/zip" else "application/vnd.sqlite3"
                // A CREATE_DOCUMENT picker can return a selected existing file for replacement.
                val picker = if (send) Intent(Intent.ACTION_OPEN_DOCUMENT_TREE) else {
                    Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("*/*")
                }
                pending = Request(scratch, if (zip) 64L * 1024 * 1024 else null, name, mime, reply)
                @Suppress("DEPRECATION")
                activity.startActivityForResult(picker, requestCode)
            } catch (error: Exception) {
                pending = null
                reply.error(errorCode(error), null, null)
            }
        }
    }

    fun onResult(code: Int, result: Int, data: Intent?): Boolean {
        if (code != requestCode) return false
        val request = pending ?: return true
        val uri = data?.data
        if (result == Activity.RESULT_CANCELED) {
            pending = null
            request.reply.success(false)
            return true
        }
        if (result != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
            pending = null
            request.reply.error("saf_invalid_result", null, null)
            return true
        }

        Thread {
            val resolver = activity.contentResolver
            var created: Uri? = null
            var cleanupFailed = false
            val failure = try {
                if (request.name != null) {
                    val document = createNew(resolver, uri, request.mime, request.name)
                    created = document
                    val expected = request.local.inputStream().use { input ->
                        (resolver.openOutputStream(document, "wt") ?: throw IOException()).use { output ->
                            copy(input, output, request.limit)
                        }
                    }
                    val actual = (resolver.openInputStream(document) ?: throw IOException()).use {
                        copy(it, null, request.limit)
                    }
                    if (!expected.contentEquals(actual)) throw IOException("read-back mismatch")
                } else {
                    if (!request.local.createNewFile()) throw IOException("stage occupied")
                    (resolver.openInputStream(uri) ?: throw IOException()).use { input ->
                        request.local.outputStream().use { output -> copy(input, output, request.limit) }
                    }
                }
                null
            } catch (error: Exception) {
                created?.let { output ->
                    cleanupFailed = !runCatching { DocumentsContract.deleteDocument(resolver, output) }
                        .getOrDefault(false)
                }
                error
            }
            activity.runOnUiThread {
                pending = null
                if (failure == null) request.reply.success(true)
                else request.reply.error(errorCode(failure), null, cleanupFailed)
            }
        }.start()
        return true
    }

    private fun createNew(resolver: ContentResolver, tree: Uri, mime: String, name: String): Uri {
        if (!DocumentsContract.isTreeUri(tree)) throw IOException("expected a tree grant")
        val parent = DocumentsContract.getTreeDocumentId(tree)
        val directory = DocumentsContract.buildDocumentUriUsingTree(tree, parent)
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parent)
        val id = DocumentsContract.Document.COLUMN_DOCUMENT_ID
        val existing = (resolver.query(children, arrayOf(id), null, null, null) ?: throw IOException())
            .use { cursor ->
                val column = cursor.getColumnIndexOrThrow(id)
                buildSet { while (cursor.moveToNext()) add(cursor.getString(column)) }
            }
        val newUri = DocumentsContract.createDocument(resolver, directory, mime, name)
            ?: throw IOException("could not create a document")
        val documentId = DocumentsContract.getDocumentId(newUri)
        if (documentId == parent || documentId in existing) throw NameCollision()
        return DocumentsContract.buildDocumentUriUsingTree(tree, documentId)
    }

    private fun copy(input: InputStream, output: OutputStream?, limit: Long?): ByteArray {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(64 * 1024)
        var size = 0L
        while (true) {
            val count = input.read(buffer)
            if (count < 0) break
            size += count
            if (limit != null && size > limit) throw SizeLimit()
            output?.write(buffer, 0, count)
            digest.update(buffer, 0, count)
        }
        output?.flush()
        return digest.digest()
    }

    private fun errorCode(error: Exception) = when (error) {
        is SecurityException -> "saf_denied"
        is SizeLimit -> "saf_size"
        is NameCollision -> "saf_collision"
        else -> "saf_io"
    }

    private class SizeLimit : IOException()
    private class NameCollision : IOException()

    private companion object {
        const val requestCode = 0x535A
    }
}
