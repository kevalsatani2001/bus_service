package com.smarttravel.saas

import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.smarttravel.saas/whatsapp_pdf"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "sharePdfToWhatsApp") {
                    val bytes = call.argument<ByteArray>("bytes")
                    val filename = call.argument<String>("filename") ?: "ticket.pdf"
                    val phone = call.argument<String>("phone") ?: ""
                    val message = call.argument<String>("message") ?: ""

                    if (bytes == null) {
                        result.error("INVALID_ARGS", "PDF bytes missing", null)
                        return@setMethodCallHandler
                    }

                    try {
                        val launched = sharePdfViaWhatsAppIntent(
                            bytes = bytes,
                            filename = filename,
                            phoneDigits = phone,
                            message = message
                        )
                        result.success(launched)
                    } catch (e: Exception) {
                        result.error("SHARE_FAILED", e.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun sharePdfViaWhatsAppIntent(
        bytes: ByteArray,
        filename: String,
        phoneDigits: String,
        message: String
    ): Boolean {
        val ticketsDir = File(cacheDir, "tickets")
        if (!ticketsDir.exists()) {
            ticketsDir.mkdirs()
        }
        val safeName = filename.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val pdfFile = File(ticketsDir, safeName)
        pdfFile.writeBytes(bytes)

        val uri = FileProvider.getUriForFile(
            this,
            "${packageName}.ticketprovider",
            pdfFile
        )

        val waInstalled = isPackageInstalled("com.whatsapp")
        val waBizInstalled = isPackageInstalled("com.whatsapp.w4b")

        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "application/pdf"
            putExtra(Intent.EXTRA_STREAM, uri)
            if (message.isNotEmpty()) {
                putExtra(Intent.EXTRA_TEXT, message)
            }
            if (phoneDigits.isNotEmpty()) {
                // Opens the passenger's chat directly in WhatsApp with the PDF attached
                putExtra("jid", "$phoneDigits@s.whatsapp.net")
            }
            clipData = ClipData.newRawUri("Bus Ticket PDF", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (waInstalled && !waBizInstalled) {
                setPackage("com.whatsapp")
            } else if (!waInstalled && waBizInstalled) {
                setPackage("com.whatsapp.w4b")
            }
        }

        if (sendIntent.`package` != null) {
            startActivity(sendIntent)
            return true
        }

        val chooser = Intent.createChooser(sendIntent, "Send Ticket PDF to WhatsApp")
        chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(chooser)
        return true
    }

    private fun isPackageInstalled(pkg: String): Boolean {
        return try {
            packageManager.getPackageInfo(pkg, PackageManager.GET_ACTIVITIES)
            true
        } catch (_: Exception) {
            false
        }
    }
}
