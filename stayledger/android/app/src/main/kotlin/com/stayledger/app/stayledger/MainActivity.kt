package com.stayledger.app.stayledger

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException

class MainActivity : FlutterActivity() {
    private val channelName = "com.stayledger.app/local_io"

    private val reqCreateDoc = 4101
    private val reqOpenBackup = 4102
    private val reqPickAttachment = 4103

    private var pendingResult: MethodChannel.Result? = null
    private var pendingExportContent: String? = null
    private var pendingAttachmentTag: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getFilesDir" -> {
                        result.success(filesDir.absolutePath)
                    }
                    "getRequestedPermissions" -> {
                        try {
                            val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                packageManager.getPackageInfo(
                                    packageName,
                                    PackageManager.PackageInfoFlags.of(PackageManager.GET_PERMISSIONS.toLong())
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                packageManager.getPackageInfo(packageName, PackageManager.GET_PERMISSIONS)
                            }
                            val perms = pkgInfo.requestedPermissions?.toList() ?: emptyList()
                            result.success(perms)
                        } catch (e: Exception) {
                            result.error("PERM_ERR", e.message, null)
                        }
                    }
                    "exportFile" -> {
                        val fileName = call.argument<String>("fileName") ?: "stayledger_export.txt"
                        val mimeType = call.argument<String>("mimeType") ?: "text/plain"
                        val content = call.argument<String>("content") ?: ""
                        if (pendingResult != null) {
                            result.error("BUSY", "Another file operation is active", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        pendingExportContent = content
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        startActivityForResult(intent, reqCreateDoc)
                    }
                    "importFile" -> {
                        if (pendingResult != null) {
                            result.error("BUSY", "Another file operation is active", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain"))
                        }
                        startActivityForResult(intent, reqOpenBackup)
                    }
                    "pickAttachment" -> {
                        val tag = call.argument<String>("tag") ?: "doc"
                        if (pendingResult != null) {
                            result.error("BUSY", "Another file operation is active", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        pendingAttachmentTag = tag
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "application/pdf"))
                        }
                        startActivityForResult(intent, reqPickAttachment)
                    }
                    "printDocument" -> {
                        val title = call.argument<String>("title") ?: "StayLedger Document"
                        val body = call.argument<String>("body") ?: ""
                        try {
                            printPlainTextPdf(title, body)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("PRINT_ERR", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val res = pendingResult ?: return
        pendingResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pendingExportContent = null
            pendingAttachmentTag = null
            res.success(null)
            return
        }

        val uri: Uri = data.data!!
        when (requestCode) {
            reqCreateDoc -> {
                val content = pendingExportContent ?: ""
                pendingExportContent = null
                try {
                    contentResolver.openOutputStream(uri)?.use { out ->
                        out.write(content.toByteArray(Charsets.UTF_8))
                        out.flush()
                    }
                    res.success(queryDisplayName(uri) ?: uri.lastPathSegment ?: "Saved")
                } catch (e: Exception) {
                    res.error("EXPORT_ERR", e.message, null)
                }
            }
            reqOpenBackup -> {
                try {
                    val content = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use {
                        it.readText()
                    } ?: ""
                    res.success(content)
                } catch (e: Exception) {
                    res.error("IMPORT_ERR", e.message, null)
                }
            }
            reqPickAttachment -> {
                val tag = pendingAttachmentTag ?: "doc"
                pendingAttachmentTag = null
                try {
                    val originalName = queryDisplayName(uri) ?: "attachment"
                    val safeName = originalName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
                    val dir = File(filesDir, "attachments").apply { mkdirs() }
                    val target = File(dir, "${tag}_${System.currentTimeMillis()}_$safeName")
                    contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(target).use { output ->
                            input.copyTo(output)
                        }
                    }
                    res.success(mapOf("path" to target.absolutePath, "name" to originalName))
                } catch (e: Exception) {
                    res.error("ATTACH_ERR", e.message, null)
                }
            }
            else -> res.success(null)
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) c.getString(0) else null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun printPlainTextPdf(title: String, body: String) {
        val printManager = getSystemService(Context.PRINT_SERVICE) as PrintManager
        val jobName = title.ifBlank { "StayLedger Receipt" }

        printManager.print(jobName, object : PrintDocumentAdapter() {
            private var totalPages = 1
            private val pageWidth = 595 // A4 pt
            private val pageHeight = 842
            private val margin = 42f
            private val lineHeight = 16f
            private var lines: List<String> = emptyList()

            override fun onLayout(
                oldAttributes: PrintAttributes?,
                newAttributes: PrintAttributes?,
                cancellationSignal: CancellationSignal?,
                callback: LayoutResultCallback,
                extras: Bundle?
            ) {
                if (cancellationSignal?.isCanceled == true) {
                    callback.onLayoutCancelled()
                    return
                }
                lines = wrapText(body, 78)
                val usableHeight = pageHeight - margin * 2 - 48f
                val linesPerPage = maxOf(1, (usableHeight / lineHeight).toInt())
                totalPages = maxOf(1, (lines.size + linesPerPage - 1) / linesPerPage)

                val info = PrintDocumentInfo.Builder("${jobName.replace(" ", "_")}.pdf")
                    .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                    .setPageCount(totalPages)
                    .build()
                callback.onLayoutFinished(info, true)
            }

            override fun onWrite(
                pages: Array<out PageRange>?,
                destination: ParcelFileDescriptor,
                cancellationSignal: CancellationSignal?,
                callback: WriteResultCallback
            ) {
                val doc = PdfDocument()
                val titlePaint = Paint().apply {
                    color = Color.rgb(30, 58, 138)
                    textSize = 18f
                    typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                    isAntiAlias = true
                }
                val textPaint = Paint().apply {
                    color = Color.rgb(30, 41, 59)
                    textSize = 10.5f
                    typeface = Typeface.MONOSPACE
                    isAntiAlias = true
                }
                val usableHeight = pageHeight - margin * 2 - 48f
                val linesPerPage = maxOf(1, (usableHeight / lineHeight).toInt())

                try {
                    for (p in 0 until totalPages) {
                        val pageInfo = PdfDocument.PageInfo.Builder(pageWidth, pageHeight, p + 1).create()
                        val page = doc.startPage(pageInfo)
                        val canvas: Canvas = page.canvas
                        var y = margin + 16f
                        if (p == 0) {
                            canvas.drawText(title, margin, y, titlePaint)
                            y += 28f
                        }
                        val start = p * linesPerPage
                        val end = minOf(lines.size, start + linesPerPage)
                        for (i in start until end) {
                            canvas.drawText(lines[i], margin, y, textPaint)
                            y += lineHeight
                        }
                        doc.finishPage(page)
                    }
                    FileOutputStream(destination.fileDescriptor).use { out ->
                        doc.writeTo(out)
                    }
                    callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
                } catch (e: IOException) {
                    callback.onWriteFailed(e.message)
                } finally {
                    doc.close()
                }
            }
        }, null)
    }

    private fun wrapText(text: String, maxChars: Int): List<String> {
        val out = mutableListOf<String>()
        for (rawLine in text.split("\n")) {
            if (rawLine.length <= maxChars) {
                out.add(rawLine)
            } else {
                var remaining = rawLine
                while (remaining.length > maxChars) {
                    val cut = remaining.lastIndexOf(' ', maxChars).let { if (it <= 0) maxChars else it }
                    out.add(remaining.substring(0, cut))
                    remaining = remaining.substring(cut).trimStart()
                }
                if (remaining.isNotEmpty()) out.add(remaining)
            }
        }
        return out
    }
}
