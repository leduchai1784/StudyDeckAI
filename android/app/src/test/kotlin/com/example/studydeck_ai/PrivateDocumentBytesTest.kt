package com.example.studydeck_ai

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.InputStream

class PrivateDocumentBytesTest {
    private fun reject(code: String, body: () -> Unit) {
        try {
            body()
            fail("Expected $code")
        } catch (error: PrivateDocumentBytes.Rejected) {
            assertEquals(code, error.code)
        }
    }

    @Test fun validNamesOnly() {
        assertEquals("Lesson.TXT", PrivateDocumentBytes.validateName("Lesson.TXT"))
        assertEquals("Luyện tập.docx", PrivateDocumentBytes.validateName("Luyện tập.docx"))
        for (name in listOf(null, "foo.pdf", "../foo.txt", "a\\b.txt", "a\n.txt",
            "x".repeat(181) + ".txt")) {
            reject("UNSUPPORTED") { PrivateDocumentBytes.validateName(name) }
        }
    }

    @Test fun prototypePdfExtensionIsOptInOnly() {
        reject("UNSUPPORTED") { PrivateDocumentBytes.validateName("lesson.pdf") }
        assertEquals("lesson.PDF", PrivateDocumentBytes.validateName("lesson.PDF", true))
        reject("UNSUPPORTED") { PrivateDocumentBytes.validateName("../lesson.pdf", true) }
        reject("UNSUPPORTED") { PrivateDocumentBytes.validateName("lesson.pdf.exe", true) }
    }

    @Test fun exactBoundaryWithoutReportedSize() {
        val bytes = ByteArray(PrivateDocumentBytes.MAX_BYTES) { (it % 251).toByte() }
        assertArrayEquals(bytes, PrivateDocumentBytes.read(ByteArrayInputStream(bytes), null) { false })
    }

    @Test fun oversizedUnknownAndLyingMetadata() {
        val bytes = ByteArray(PrivateDocumentBytes.MAX_BYTES + 1)
        for (reported in listOf(null, 1L, PrivateDocumentBytes.MAX_BYTES.toLong())) {
            reject("OVERSIZED") { PrivateDocumentBytes.read(ByteArrayInputStream(bytes), reported) { false } }
        }
    }

    @Test fun rejectsReportedOversizeBeforeRead() {
        val stream = object : InputStream() {
            override fun read(): Int = throw AssertionError("Must not read")
        }
        reject("OVERSIZED") {
            PrivateDocumentBytes.read(stream, PrivateDocumentBytes.MAX_BYTES.toLong() + 1) { false }
        }
    }

    @Test fun emptyAndCancelled() {
        reject("EMPTY") { PrivateDocumentBytes.read(ByteArrayInputStream(byteArrayOf()), 0L) { false } }
        reject("UNREADABLE") { PrivateDocumentBytes.read(ByteArrayInputStream(byteArrayOf(1)), 1L) { true } }
    }

    @Test fun cancellationAfterReadNeverReturnsBytes() {
        var cancelled = false
        val stream = object : InputStream() {
            override fun read() = 1
            override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                buffer[offset] = 1
                cancelled = true
                return 1
            }
        }
        reject("UNREADABLE") { PrivateDocumentBytes.read(stream, null) { cancelled } }
    }

    @Test fun brokenZeroReadFailsClosed() {
        val stream = object : InputStream() {
            override fun read() = 1
            override fun read(buffer: ByteArray, offset: Int, length: Int) = 0
        }
        reject("UNREADABLE") { PrivateDocumentBytes.read(stream, null) { false } }
    }
}
