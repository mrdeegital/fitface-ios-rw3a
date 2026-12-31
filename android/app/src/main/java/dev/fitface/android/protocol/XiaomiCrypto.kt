package dev.fitface.android.protocol

import java.security.MessageDigest
import java.security.SecureRandom
import java.util.zip.CRC32
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

class XiaomiCryptoException(message: String) : Exception(message)

data class XiaomiSessionKeys(
    val decryptionKey: ByteArray,
    val encryptionKey: ByteArray,
    val decryptionNonce: ByteArray,
    val encryptionNonce: ByteArray
)

/**
 * Pure JCA implementation of Xiaomi BLE V1 cryptography:
 * - HKDF-like key derivation with "miwear-auth" label
 * - HMAC-SHA256 mutual nonce verification
 * - RFC 3610 AES-128-CCM (12-byte nonce, 4-byte MAC tag, empty AAD) matching XiaomiCrypto.swift & Gadgetbridge.
 */
object XiaomiCrypto {
    private val MIWEAR_AUTH_LABEL = "miwear-auth".toByteArray(Charsets.UTF_8)
    const val CCM_TAG_LENGTH = 4
    private val secureRandom = SecureRandom()

    fun parseAuthKey(hexString: String): ByteArray {
        var cleaned = hexString.trim()
            .replace(" ", "")
            .replace(":", "")
            .replace("-", "")
        if (cleaned.startsWith("0x", ignoreCase = true)) {
            cleaned = cleaned.substring(2)
        }
        if (cleaned.length != 32) {
            throw XiaomiCryptoException("Xiaomi Auth Key harus tepat 32 karakter hex (16 byte).")
        }
        return ByteArray(16) { idx ->
            val part = cleaned.substring(idx * 2, idx * 2 + 2)
            part.toIntOrNull(16)?.toByte()
                ?: throw XiaomiCryptoException("Xiaomi Auth Key mengandung karakter non-hexadecimal.")
        }
    }

    fun randomBytes(count: Int): ByteArray = ByteArray(count).also { secureRandom.nextBytes(it) }

    fun hmacSha256(key: ByteArray, message: ByteArray): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        return mac.doFinal(message)
    }

    fun deriveKeyMaterial(secretKey: ByteArray, phoneNonce: ByteArray, watchNonce: ByteArray): ByteArray {
        if (secretKey.size != 16) throw XiaomiCryptoException("Panjang Auth Key tidak valid.")
        if (phoneNonce.size != 16 || watchNonce.size != 16) {
            throw XiaomiCryptoException("Panjang nonce handshake harus 16 byte.")
        }
        val combinedNonces = ByteArray(32)
        System.arraycopy(phoneNonce, 0, combinedNonces, 0, 16)
        System.arraycopy(watchNonce, 0, combinedNonces, 16, 16)

        val prk = hmacSha256(combinedNonces, secretKey)
        val output = ByteArray(64)
        var outPos = 0
        var previous = ByteArray(0)
        var counter = 1

        while (outPos < 64) {
            val blockInput = ByteArray(previous.size + MIWEAR_AUTH_LABEL.size + 1)
            System.arraycopy(previous, 0, blockInput, 0, previous.size)
            System.arraycopy(MIWEAR_AUTH_LABEL, 0, blockInput, previous.size, MIWEAR_AUTH_LABEL.size)
            blockInput[blockInput.size - 1] = counter.toByte()

            previous = hmacSha256(prk, blockInput)
            val toCopy = minOf(previous.size, 64 - outPos)
            System.arraycopy(previous, 0, output, outPos, toCopy)
            outPos += toCopy
            counter++
        }
        return output
    }

    private fun aes128EcbBlock(key: ByteArray, block: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/ECB/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"))
        return cipher.doFinal(block)
    }

    private fun makeCounterBlock(nonce12: ByteArray, counter: Int): ByteArray {
        val a = ByteArray(16)
        a[0] = 0x02
        System.arraycopy(nonce12, 0, a, 1, 12)
        a[13] = ((counter ushr 16) and 0xFF).toByte()
        a[14] = ((counter ushr 8) and 0xFF).toByte()
        a[15] = (counter and 0xFF).toByte()
        return a
    }

    private fun computeCbcMac(key: ByteArray, nonce12: ByteArray, plaintext: ByteArray): ByteArray {
        val b0 = ByteArray(16)
        b0[0] = 0x0A
        System.arraycopy(nonce12, 0, b0, 1, 12)
        val msgLen = plaintext.size
        b0[13] = ((msgLen ushr 16) and 0xFF).toByte()
        b0[14] = ((msgLen ushr 8) and 0xFF).toByte()
        b0[15] = (msgLen and 0xFF).toByte()

        var x = aes128EcbBlock(key, b0)
        var offset = 0
        while (offset < plaintext.size) {
            val block = ByteArray(16)
            val chunkLen = minOf(16, plaintext.size - offset)
            for (i in 0 until chunkLen) {
                block[i] = (plaintext[offset + i].toInt() xor x[i].toInt()).toByte()
            }
            for (i in chunkLen until 16) {
                block[i] = x[i]
            }
            x = aes128EcbBlock(key, block)
            offset += 16
        }
        return x.copyOfRange(0, CCM_TAG_LENGTH)
    }

    fun aes128CcmEncrypt(key: ByteArray, nonce12: ByteArray, plaintext: ByteArray): ByteArray {
        if (key.size != 16) throw XiaomiCryptoException("Panjang kunci AES harus 16 byte.")
        if (nonce12.size != 12) throw XiaomiCryptoException("Panjang nonce AES-CCM harus 12 byte.")

        val rawTag = computeCbcMac(key, nonce12, plaintext)
        val s0 = aes128EcbBlock(key, makeCounterBlock(nonce12, 0))

        val out = ByteArray(plaintext.size + CCM_TAG_LENGTH)
        var offset = 0
        var blockIndex = 1
        while (offset < plaintext.size) {
            val s = aes128EcbBlock(key, makeCounterBlock(nonce12, blockIndex))
            val chunkLen = minOf(16, plaintext.size - offset)
            for (i in 0 until chunkLen) {
                out[offset + i] = (plaintext[offset + i].toInt() xor s[i].toInt()).toByte()
            }
            offset += 16
            blockIndex++
        }
        for (i in 0 until CCM_TAG_LENGTH) {
            out[plaintext.size + i] = (rawTag[i].toInt() xor s0[i].toInt()).toByte()
        }
        return out
    }

    fun aes128CcmDecrypt(
        key: ByteArray,
        nonce12: ByteArray,
        ciphertextWithTag: ByteArray,
        verifyTag: Boolean = true
    ): ByteArray {
        if (key.size != 16) throw XiaomiCryptoException("Panjang kunci AES harus 16 byte.")
        if (nonce12.size != 12) throw XiaomiCryptoException("Panjang nonce AES-CCM harus 12 byte.")
        if (ciphertextWithTag.size < CCM_TAG_LENGTH) {
            throw XiaomiCryptoException("Ciphertext AES-CCM terlalu pendek untuk MAC tag 4-byte.")
        }

        val ctLen = ciphertextWithTag.size - CCM_TAG_LENGTH
        val pt = ByteArray(ctLen)
        var offset = 0
        var blockIndex = 1
        while (offset < ctLen) {
            val s = aes128EcbBlock(key, makeCounterBlock(nonce12, blockIndex))
            val chunkLen = minOf(16, ctLen - offset)
            for (i in 0 until chunkLen) {
                pt[offset + i] = (ciphertextWithTag[offset + i].toInt() xor s[i].toInt()).toByte()
            }
            offset += 16
            blockIndex++
        }

        if (verifyTag) {
            val computedRawTag = computeCbcMac(key, nonce12, pt)
            val s0 = aes128EcbBlock(key, makeCounterBlock(nonce12, 0))
            var diff = 0
            for (i in 0 until CCM_TAG_LENGTH) {
                val expected = (computedRawTag[i].toInt() xor s0[i].toInt()) and 0xFF
                val actual = ciphertextWithTag[ctLen + i].toInt() and 0xFF
                diff = diff or (expected xor actual)
            }
            if (diff != 0) {
                throw XiaomiCryptoException("Verifikasi MAC tag AES-128-CCM gagal.")
            }
        }
        return pt
    }

    fun md5(data: ByteArray): ByteArray = MessageDigest.getInstance("MD5").digest(data)

    fun sha256Hex(data: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(data).joinToString("") { "%02x".format(it) }

    fun md5Hex(data: ByteArray): String =
        md5(data).joinToString("") { "%02x".format(it) }

    fun crc32(data: ByteArray): Long {
        val c = CRC32()
        c.update(data)
        return c.value and 0xFFFFFFFFL
    }

    fun constantTimeEquals(a: ByteArray, b: ByteArray): Boolean {
        if (a.size != b.size) return false
        var diff = 0
        for (i in a.indices) {
            diff = diff or ((a[i].toInt() xor b[i].toInt()) and 0xFF)
        }
        return diff == 0
    }
}

class XiaomiBleCryptoSession(
    val secretKey: ByteArray,
    val phoneNonce: ByteArray = XiaomiCrypto.randomBytes(16)
) {
    init {
        if (secretKey.size != 16) throw XiaomiCryptoException("Auth Key harus 16 byte.")
        if (phoneNonce.size != 16) throw XiaomiCryptoException("Phone nonce harus 16 byte.")
    }

    var watchNonce: ByteArray? = null
        private set
    var keys: XiaomiSessionKeys? = null
        private set
    var isAuthenticated: Boolean = false
        private set

    fun deriveAndVerifyWatch(watchNonce: ByteArray, watchHmac: ByteArray): ByteArray {
        val material = XiaomiCrypto.deriveKeyMaterial(secretKey, phoneNonce, watchNonce)
        val derived = XiaomiSessionKeys(
            decryptionKey = material.copyOfRange(0, 16),
            encryptionKey = material.copyOfRange(16, 32),
            decryptionNonce = material.copyOfRange(32, 36),
            encryptionNonce = material.copyOfRange(36, 40)
        )

        val watchMsg = ByteArray(32)
        System.arraycopy(watchNonce, 0, watchMsg, 0, 16)
        System.arraycopy(phoneNonce, 0, watchMsg, 16, 16)
        val expectedWatchHmac = XiaomiCrypto.hmacSha256(derived.decryptionKey, watchMsg)
        if (!XiaomiCrypto.constantTimeEquals(expectedWatchHmac, watchHmac)) {
            throw XiaomiCryptoException("Verifikasi HMAC jam gagal — periksa Xiaomi Auth Key 32-hex Anda.")
        }

        this.watchNonce = watchNonce.copyOf()
        this.keys = derived

        val phoneMsg = ByteArray(32)
        System.arraycopy(phoneNonce, 0, phoneMsg, 0, 16)
        System.arraycopy(watchNonce, 0, phoneMsg, 16, 16)
        return XiaomiCrypto.hmacSha256(derived.encryptionKey, phoneMsg)
    }

    fun markAuthenticated() {
        if (keys == null) throw XiaomiCryptoException("Kunci sesi belum diturunkan.")
        isAuthenticated = true
    }

    fun encrypt(plaintext: ByteArray, counter: Int): ByteArray {
        val k = keys ?: throw XiaomiCryptoException("Kunci sesi belum diturunkan.")
        return XiaomiCrypto.aes128CcmEncrypt(k.encryptionKey, buildNonce12(k.encryptionNonce, counter), plaintext)
    }

    fun decrypt(ciphertext: ByteArray, counter: Int = 0, verifyMac: Boolean = true): ByteArray {
        val k = keys ?: throw XiaomiCryptoException("Kunci sesi belum diturunkan.")
        return XiaomiCrypto.aes128CcmDecrypt(k.decryptionKey, buildNonce12(k.decryptionNonce, counter), ciphertext, verifyMac)
    }

    private fun buildNonce12(baseNonce4: ByteArray, counter: Int): ByteArray {
        val nonce = ByteArray(12)
        System.arraycopy(baseNonce4, 0, nonce, 0, 4)
        // bytes 4..7 remain 0
        nonce[8] = (counter and 0xFF).toByte()
        nonce[9] = ((counter ushr 8) and 0xFF).toByte()
        nonce[10] = ((counter ushr 16) and 0xFF).toByte()
        nonce[11] = ((counter ushr 24) and 0xFF).toByte()
        return nonce
    }
}
