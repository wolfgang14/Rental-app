package com.stayledger.app.stayledger

import android.app.Activity
import android.app.backup.BackupManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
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
import android.provider.ContactsContract
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

class MainActivity : FlutterActivity() {
    private val channelName = "com.stayledger.app/local_io"

    private val reqCreateDoc = 4101
    private val reqOpenBackup = 4102
    private val reqPickAttachment = 4103
    private val reqPickCloudTarget = 4104
    private val reqPickCloudRestore = 4105
    private val reqPickContact = 4106

    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var pendingResult: MethodChannel.Result? = null
    private var pendingExportContent: String? = null
    private var pendingAttachmentTag: String? = null
    private var pendingCloudFileName: String? = null

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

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
                    "scheduleAlerts" -> {
                        try {
                            val json = call.argument<String>("alerts") ?: "[]"
                            OverdueAlerts.save(this, json)
                            askForNotifications(json)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ALERT_ERR", e.message, null)
                        }
                    }
                    "isOnline" -> {
                        result.success(isDeviceOnline())
                    }
                    "notifyOsBackupDataChanged" -> {
                        try {
                            BackupManager(this).dataChanged()
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "hasPersistableUriPermission" -> {
                        val uriStr = call.argument<String>("uri") ?: ""
                        if (uriStr.isBlank()) {
                            result.success(false)
                        } else {
                            val hasPerm = try {
                                contentResolver.persistedUriPermissions.any {
                                    it.uri.toString() == uriStr && it.isWritePermission
                                }
                            } catch (_: Exception) {
                                false
                            }
                            result.success(hasPerm)
                        }
                    }
                    "releaseCloudBackupUri" -> {
                        val uriStr = call.argument<String>("uri") ?: ""
                        try {
                            if (uriStr.isNotBlank()) {
                                contentResolver.releasePersistableUriPermission(
                                    Uri.parse(uriStr),
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                                )
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "pickCloudBackupTarget" -> {
                        val fileName = call.argument<String>("fileName") ?: "stayledger_db.json"
                        val mimeType = call.argument<String>("mimeType") ?: "application/json"
                        if (pendingResult != null) {
                            result.error("BUSY", "Another file operation is active", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        pendingCloudFileName = fileName
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                            )
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        startActivityForResult(intent, reqPickCloudTarget)
                    }
                    "pickCloudRestoreSource" -> {
                        if (pendingResult != null) {
                            result.error("BUSY", "Another file operation is active", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                            )
                            type = "*/*"
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf(
                                    "application/json",
                                    "application/zip",
                                    "application/x-zip-compressed",
                                    "text/plain",
                                    "application/octet-stream"
                                )
                            )
                        }
                        startActivityForResult(intent, reqPickCloudRestore)
                    }
                    "writeCloudBackup" -> {
                        val uriStr = call.argument<String>("uri") ?: ""
                        val jsonContent = call.argument<String>("jsonContent") ?: ""
                        val includeAttachments = call.argument<Boolean>("includeAttachments") ?: false
                        if (uriStr.isBlank()) {
                            result.error("CLOUD_ARG_ERR", "No cloud backup URI linked", null)
                            return@setMethodCallHandler
                        }
                        ioExecutor.execute {
                            try {
                                val res = writeBackupToUri(Uri.parse(uriStr), jsonContent, includeAttachments)
                                try {
                                    BackupManager(this).dataChanged()
                                } catch (_: Exception) {
                                }
                                runOnUiThread { result.success(res) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("CLOUD_WRITE_ERR", e.message ?: "Failed to sync backup", null)
                                }
                            }
                        }
                    }
                    "readCloudBackup" -> {
                        val uriStr = call.argument<String>("uri") ?: ""
                        if (uriStr.isBlank()) {
                            result.error("CLOUD_ARG_ERR", "No cloud backup URI linked", null)
                            return@setMethodCallHandler
                        }
                        ioExecutor.execute {
                            try {
                                val res = readBackupFromUri(Uri.parse(uriStr))
                                runOnUiThread { result.success(res) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("CLOUD_READ_ERR", e.message ?: "Failed to read backup", null)
                                }
                            }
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
                    "pickPhoneContact" -> {
                        if (pendingResult != null) {
                            result.error("BUSY", "Another picker operation is active", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        try {
                            val intent = Intent(
                                Intent.ACTION_PICK,
                                ContactsContract.CommonDataKinds.Phone.CONTENT_URI
                            )
                            startActivityForResult(intent, reqPickContact)
                        } catch (e: Exception) {
                            pendingResult = null
                            result.error("CONTACT_ERR", e.message ?: "Unable to open contacts picker", null)
                        }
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

    private fun isDeviceOnline(): Boolean {
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val net = cm.activeNetwork ?: return false
                val caps = cm.getNetworkCapabilities(net) ?: return false
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                    (Build.VERSION.SDK_INT < Build.VERSION_CODES.N ||
                        caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED))
            } else {
                @Suppress("DEPRECATION")
                cm.activeNetworkInfo?.isConnected == true
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun openOutputStreamTruncate(uri: Uri) =
        try {
            contentResolver.openOutputStream(uri, "wt")
                ?: contentResolver.openOutputStream(uri, "w")
        } catch (_: Exception) {
            contentResolver.openOutputStream(uri, "w")
        }

    private fun writeBackupToUri(
        uri: Uri,
        jsonContent: String,
        includeAttachments: Boolean
    ): Map<String, Any> {
        val displayName = queryDisplayName(uri) ?: "stayledger_db.json"
        val writeZip = includeAttachments && displayName.lowercase().endsWith(".zip")
        var bytesWritten = 0L
        var attachmentsCount = 0

        val outStream = openOutputStreamTruncate(uri)
            ?: throw IOException("Unable to open backup destination stream")

        outStream.use { rawOut ->
            if (writeZip) {
                val zipBytesOut = ByteArrayOutputStream()
                ZipOutputStream(zipBytesOut).use { zos ->
                    val dbBytes = jsonContent.toByteArray(Charsets.UTF_8)
                    zos.putNextEntry(ZipEntry("stayledger_db.json"))
                    zos.write(dbBytes)
                    zos.closeEntry()

                    val attachDir = File(filesDir, "attachments")
                    if (attachDir.exists() && attachDir.isDirectory) {
                        val files = attachDir.listFiles() ?: emptyArray()
                        for (f in files) {
                            if (!f.isFile || f.name.endsWith(".tmp")) continue
                            zos.putNextEntry(ZipEntry("attachments/${f.name}"))
                            FileInputStream(f).use { fis -> fis.copyTo(zos) }
                            zos.closeEntry()
                            attachmentsCount++
                        }
                    }
                }
                val payload = zipBytesOut.toByteArray()
                rawOut.write(payload)
                rawOut.flush()
                bytesWritten = payload.size.toLong()
            } else {
                val dbBytes = jsonContent.toByteArray(Charsets.UTF_8)
                rawOut.write(dbBytes)
                rawOut.flush()
                bytesWritten = dbBytes.size.toLong()
            }
        }

        return mapOf(
            "ok" to true,
            "bytes" to bytesWritten,
            "attachmentsCount" to attachmentsCount,
            "name" to displayName,
            "isZip" to writeZip
        )
    }

    private fun readBackupFromUri(uri: Uri): Map<String, Any?> {
        val displayName = queryDisplayName(uri) ?: "backup"
        val inStream = contentResolver.openInputStream(uri)
            ?: throw IOException("Unable to open selected backup file")

        val buffered = BufferedInputStream(inStream)
        buffered.mark(4)
        val header = ByteArray(4)
        val readLen = buffered.read(header)
        buffered.reset()

        val looksZip = (readLen >= 2 && header[0] == 0x50.toByte() && header[1] == 0x4B.toByte()) ||
            displayName.lowercase().endsWith(".zip")

        if (looksZip) {
            var dbJson: String? = null
            var restoredAttachments = 0
            val attachDir = File(filesDir, "attachments").apply { mkdirs() }
            val canonicalBase = attachDir.canonicalPath + File.separator

            buffered.use { stream ->
                ZipInputStream(stream).use { zis ->
                    var entry = zis.nextEntry
                    while (entry != null) {
                        if (!entry.isDirectory) {
                            val name = entry.name.replace('\\', '/')
                            if (name == "stayledger_db.json" || name.endsWith("/stayledger_db.json")) {
                                dbJson = zis.readBytes().toString(Charsets.UTF_8)
                            } else if (name.startsWith("attachments/") && !name.endsWith(".tmp")) {
                                val fileName = name.substringAfter("attachments/").substringAfterLast('/')
                                if (fileName.isNotBlank() && fileName != "." && fileName != "..") {
                                    val dest = File(attachDir, fileName)
                                    if (dest.canonicalPath.startsWith(canonicalBase)) {
                                        FileOutputStream(dest).use { fos ->
                                            zis.copyTo(fos)
                                        }
                                        restoredAttachments++
                                    }
                                }
                            }
                        }
                        zis.closeEntry()
                        entry = zis.nextEntry
                    }
                }
            }

            if (dbJson == null) {
                throw IOException("ZIP archive does not contain stayledger_db.json")
            }

            return mapOf(
                "ok" to true,
                "uri" to uri.toString(),
                "name" to displayName,
                "content" to dbJson,
                "restoredAttachments" to restoredAttachments,
                "isZip" to true
            )
        } else {
            val content = buffered.bufferedReader(Charsets.UTF_8).use { it.readText() }
            return mapOf(
                "ok" to true,
                "uri" to uri.toString(),
                "name" to displayName,
                "content" to content,
                "restoredAttachments" to 0,
                "isZip" to false
            )
        }
    }

    private var askedForNotifications = false

    private fun askForNotifications(json: String) {
        if (Build.VERSION.SDK_INT < 33 || askedForNotifications || json == "[]") return
        val permission = "android.permission.POST_NOTIFICATIONS"
        if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return
        askedForNotifications = true
        requestPermissions(arrayOf(permission), 4107)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4107) OverdueAlerts.schedule(this)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val res = pendingResult ?: return
        pendingResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pendingExportContent = null
            pendingAttachmentTag = null
            pendingCloudFileName = null
            res.success(null)
            return
        }

        val uri: Uri = data.data!!
        when (requestCode) {
            reqPickCloudTarget -> {
                val fallbackName = pendingCloudFileName ?: "stayledger_db.json"
                pendingCloudFileName = null
                try {
                    val flags = data.flags and (
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                        )
                    contentResolver.takePersistableUriPermission(
                        uri,
                        if (flags != 0) flags else (
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                            )
                    )
                } catch (_: Exception) {
                    // Some providers grant temporary access without persistable flags.
                }
                val name = queryDisplayName(uri) ?: fallbackName
                res.success(mapOf("uri" to uri.toString(), "name" to name))
            }
            reqPickCloudRestore -> {
                try {
                    val flags = data.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION
                    if (flags != 0) {
                        contentResolver.takePersistableUriPermission(uri, flags)
                    }
                } catch (_: Exception) {
                }
                ioExecutor.execute {
                    try {
                        val payload = readBackupFromUri(uri)
                        runOnUiThread { res.success(payload) }
                    } catch (e: Exception) {
                        runOnUiThread {
                            res.error("CLOUD_READ_ERR", e.message ?: "Failed to read backup", null)
                        }
                    }
                }
            }
            reqCreateDoc -> {
                val content = pendingExportContent ?: ""
                pendingExportContent = null
                try {
                    openOutputStreamTruncate(uri)?.use { out ->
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
            reqPickContact -> {
                try {
                    val projection = arrayOf(
                        ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                        ContactsContract.CommonDataKinds.Phone.NUMBER
                    )
                    val contact = contentResolver.query(uri, projection, null, null, null)?.use { c ->
                        if (c.moveToFirst()) {
                            val nameIdx = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
                            val phoneIdx = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
                            val name = if (nameIdx >= 0) (c.getString(nameIdx) ?: "").trim() else ""
                            val phone = if (phoneIdx >= 0) (c.getString(phoneIdx) ?: "").trim() else ""
                            mapOf("name" to name, "phone" to phone)
                        } else {
                            null
                        }
                    }
                    res.success(contact)
                } catch (e: Exception) {
                    res.error("CONTACT_ERR", e.message ?: "Failed to read contact", null)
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
