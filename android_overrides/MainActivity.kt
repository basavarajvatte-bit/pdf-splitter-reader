package com.example.pdf_splitter_reader

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.io.MemoryUsageSetting
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.OutputStream
import java.util.concurrent.Executors

// Native side of the app (simple English comments).
// - Picks files with the system picker (no storage permission needed)
// - Splits PDFs by COPYING page objects (no re-render, no re-compress)
// - Saves, shares, opens folder
class MainActivity : FlutterActivity() {
    private val channelName = "pdfsplit"
    private lateinit var channel: MethodChannel
    private var pending: MethodChannel.Result? = null
    private val reqPdf = 1001
    private val reqDir = 1002
    private val worker = Executors.newSingleThreadExecutor() // heavy work, off the UI thread
    private val ui = Handler(Looper.getMainLooper())

    // Keeps the opened file handles alive so "/proc/self/fd/N" paths stay valid.
    private val openFds = HashMap<String, ParcelFileDescriptor>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PDFBoxResourceLoader.init(applicationContext)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pickPdf" -> {
                    pending = result
                    val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/pdf"
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                    }
                    startActivityForResult(i, reqPdf)
                }
                "pickFolder" -> {
                    pending = result
                    val i = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                    }
                    startActivityForResult(i, reqDir)
                }
                "openUri" -> {
                    try {
                        val uri = Uri.parse(call.argument<String>("uri")!!)
                        result.success(describe(uri))
                    } catch (e: Exception) {
                        result.error("OPEN", e.message, null)
                    }
                }
                "copyToCache" -> worker.execute {
                    try {
                        val uri = Uri.parse(call.argument<String>("uri")!!)
                        val out = File(cacheDir, "copy_${System.currentTimeMillis()}.pdf")
                        contentResolver.openInputStream(uri)!!.use { input ->
                            out.outputStream().use { input.copyTo(it, 1 shl 20) } // streamed copy
                        }
                        ui.post { result.success(out.absolutePath) }
                    } catch (e: Exception) {
                        ui.post { result.error("COPY", e.message, null) }
                    }
                }
                "pageCount" -> {
                    // Counts pages with PDFBox (more forgiving than the viewer on odd files).
                    val path = call.argument<String>("path")!!
                    val uri = call.argument<String>("uri")
                    worker.execute {
                        try {
                            val n = loadPdf(path, uri).use { it.numberOfPages }
                            ui.post { result.success(n) }
                        } catch (e: Throwable) {
                            ui.post { result.error("COUNT", friendly(e), null) }
                        }
                    }
                }
                "split" -> {
                    val path = call.argument<String>("path")!!
                    val uri = call.argument<String>("uri")
                    val base = call.argument<String>("base")!!
                    val folder = call.argument<String>("folder")
                    @Suppress("UNCHECKED_CAST")
                    val ranges = (call.argument<List<List<Int>>>("ranges")!!)
                    worker.execute {
                        try {
                            val res = doSplit(path, uri, base, ranges, folder)
                            ui.post { result.success(res) }
                        } catch (e: Throwable) {
                            ui.post { result.error("SPLIT", friendly(e), null) }
                        }
                    }
                }
                "share" -> {
                    try {
                        val uri = Uri.parse(call.argument<String>("uri")!!)
                        val i = Intent(Intent.ACTION_SEND).apply {
                            type = "application/pdf"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(i, null))
                        result.success(null)
                    } catch (e: Exception) { result.error("SHARE", e.message, null) }
                }
                "openFolder" -> {
                    try {
                        val folder = call.argument<String?>("folder")
                        val docUri = if (folder != null) {
                            val tree = Uri.parse(folder)
                            DocumentsContract.buildDocumentUriUsingTree(
                                tree, DocumentsContract.getTreeDocumentId(tree))
                        } else {
                            Uri.parse("content://com.android.externalstorage.documents/document/primary%3ADocuments%2FPDF%20Splitter")
                        }
                        val i = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(docUri, "vnd.android.document/directory")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(i)
                        result.success(null)
                    } catch (e: Exception) { result.error("FOLDER", e.message, null) }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != reqPdf && requestCode != reqDir) return
        val r = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { r.success(null); return }
        try {
            if (requestCode == reqPdf) {
                try {
                    contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                } catch (_: Exception) { }
                r.success(describe(uri))
            } else {
                contentResolver.takePersistableUriPermission(uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                r.success(uri.toString())
            }
        } catch (e: Exception) { r.error("PICK", e.message, null) }
    }

    // Opens the file handle (no copy!) and returns name, size and a path the viewer can read.
    private fun describe(uri: Uri): Map<String, Any> {
        openFds.remove(uri.toString())?.close()
        val pfd = contentResolver.openFileDescriptor(uri, "r")!!
        openFds[uri.toString()] = pfd
        var name = "file.pdf"
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) name = it.getString(0) ?: name
        }
        return mapOf(
            "uri" to uri.toString(),
            "path" to "/proc/self/fd/${pfd.fd}",
            "name" to name,
            "size" to pfd.statSize
        )
    }

    private fun sizeOf(uri: Uri): Long =
        contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } ?: 0L

    private fun friendly(e: Throwable): String = when {
        e.message?.contains("password", true) == true ->
            "This PDF is password protected. Remove the password first, then split."
        e is OutOfMemoryError -> "Phone ran out of memory. Close other apps and try again."
        else -> e.message ?: e.toString()
    }

    // Creates the output file and returns (stream, uri).
    private fun createOutput(name: String, folder: String?): Pair<OutputStream, Uri> {
        if (folder != null) {
            val tree = Uri.parse(folder)
            val parent = DocumentsContract.buildDocumentUriUsingTree(
                tree, DocumentsContract.getTreeDocumentId(tree))
            val doc = DocumentsContract.createDocument(contentResolver, parent, "application/pdf", name)
                ?: throw RuntimeException("Could not create file in chosen folder")
            return Pair(contentResolver.openOutputStream(doc)!!, doc)
        }
        // Default: Documents/PDF Splitter (Android 10 and newer)
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf")
            if (Build.VERSION.SDK_INT >= 29)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "Documents/PDF Splitter")
        }
        val uri = contentResolver.insert(MediaStore.Files.getContentUri("external"), values)
            ?: throw RuntimeException("Could not create output file")
        return Pair(contentResolver.openOutputStream(uri)!!, uri)
    }

    // Opens a PDF from the fast path. If that fails (e.g. "/proc/self/fd" not readable),
    // copies the file into app cache and tries again. Password errors are passed on.
    private fun loadPdf(path: String, uri: String?): PDDocument {
        try {
            return PDDocument.load(File(path), MemoryUsageSetting.setupTempFileOnly())
        } catch (e: InvalidPasswordException) {
            throw e
        } catch (e: Exception) {
            if (uri == null) throw e
            val copy = File(cacheDir, "copy_${System.currentTimeMillis()}.pdf")
            contentResolver.openInputStream(Uri.parse(uri))!!.use { input ->
                copy.outputStream().use { input.copyTo(it, 1 shl 20) }
            }
            return PDDocument.load(copy, MemoryUsageSetting.setupTempFileOnly())
        }
    }

    private fun doSplit(path: String, srcUri: String?, base: String, ranges: List<List<Int>>, folder: String?): Map<String, Any> {
        val start = System.currentTimeMillis()
        val parts = ArrayList<Map<String, Any>>()
        // Scratch file on disk, so big PDFs never sit fully in RAM.
        loadPdf(path, srcUri).use { src ->
            for ((idx, r) in ranges.withIndex()) {
                val from = r[0]; val to = r[1]
                val out = PDDocument(MemoryUsageSetting.setupTempFileOnly())
                try {
                    // importPage copies the page object as it is (no re-render).
                    for (p in (from - 1) until to) out.importPage(src.getPage(p))
                    val name = "${base}_part${idx + 1}.pdf"
                    val (stream, uri) = createOutput(name, folder)
                    stream.use { out.save(it) }
                    parts.add(mapOf("name" to name, "uri" to uri.toString(), "size" to sizeOf(uri)))
                } finally {
                    out.close()
                }
                val done = idx + 1
                ui.post { channel.invokeMethod("progress", mapOf("done" to done, "total" to ranges.size)) }
            }
        }
        return mapOf("parts" to parts, "millis" to (System.currentTimeMillis() - start))
    }
}
