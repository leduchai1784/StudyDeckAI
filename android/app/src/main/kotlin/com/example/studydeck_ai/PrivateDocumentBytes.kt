package com.example.studydeck_ai

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.util.Locale

internal object PrivateDocumentBytes {
    const val MAX_BYTES = 256 * 1024
    class Rejected(val code: String) : Exception(code)

    fun validateName(name: String?, allowPdf: Boolean = false): String {
        if (name == null || name.length > 180 ||
            name.any { it == '/' || it == '\\' || it.code < 32 || it.code == 127 }) {
            throw Rejected("UNSUPPORTED")
        }
        val lower = name.lowercase(Locale.ROOT)
        if (!lower.endsWith(".txt") && !lower.endsWith(".docx") &&
            !(allowPdf && lower.endsWith(".pdf"))) {
            throw Rejected("UNSUPPORTED")
        }
        return name
    }

    fun read(input: InputStream, reportedSize: Long?, cancelled: () -> Boolean): ByteArray {
        if (reportedSize != null && reportedSize > MAX_BYTES) throw Rejected("OVERSIZED")
        val output = ByteArrayOutputStream()
        val block = ByteArray(8192)
        while (true) {
            if (cancelled()) throw Rejected("UNREADABLE")
            // Read at most one byte beyond the limit to detect an understated size.
            val count = input.read(block, 0, minOf(block.size, MAX_BYTES - output.size() + 1))
            if (cancelled()) throw Rejected("UNREADABLE")
            if (count < 0) break
            if (count == 0) throw Rejected("UNREADABLE")
            if (count > MAX_BYTES - output.size()) throw Rejected("OVERSIZED")
            output.write(block, 0, count)
        }
        if (output.size() == 0) throw Rejected("EMPTY")
        return output.toByteArray()
    }
}
