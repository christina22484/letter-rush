package com.example.domain

/**
 * Standard ISO/IEC 18004 Version 2-M (25x25) pure-Kotlin QR matrix encoder.
 * Encodes up to 28 UTF-8 bytes (e.g. "LETTERRUSH:AB23CD") offline with zero dependencies.
 */
object QrMatrixGenerator {

    private const val SIZE = 25
    private const val DATA_CODEWORDS = 28
    private const val EC_CODEWORDS = 16

    fun generate(payload: String): Array<BooleanArray> {
        val bytes = payload.toByteArray(Charsets.UTF_8).take(26)
        val bits = IntArray(DATA_CODEWORDS * 8)
        var bitIdx = 0

        fun appendBits(value: Int, count: Int) {
            for (i in count - 1 downTo 0) {
                if (bitIdx < bits.size) {
                    bits[bitIdx++] = (value ushr i) and 1
                }
            }
        }

        // Byte mode indicator (0100) + 8-bit length
        appendBits(0b0100, 4)
        appendBits(bytes.size, 8)
        for (b in bytes) {
            appendBits(b.toInt() and 0xFF, 8)
        }
        // Terminator (up to 4 zero bits)
        val terminatorLen = minOf(4, bits.size - bitIdx)
        appendBits(0, terminatorLen)
        while (bitIdx % 8 != 0 && bitIdx < bits.size) {
            bits[bitIdx++] = 0
        }
        // Pad codewords 0xEC, 0x11
        var padByteIdx = 0
        while (bitIdx < bits.size) {
            appendBits(if (padByteIdx % 2 == 0) 0xEC else 0x11, 8)
            padByteIdx++
        }

        val dataCodewords = IntArray(DATA_CODEWORDS) { i ->
            var v = 0
            for (b in 0 until 8) {
                v = (v shl 1) or bits[i * 8 + b]
            }
            v
        }
        val ecCodewords = computeReedSolomonEc(dataCodewords, EC_CODEWORDS)
        val allCodewords = dataCodewords + ecCodewords

        val baseModules = Array(SIZE) { BooleanArray(SIZE) }
        val isFunction = Array(SIZE) { BooleanArray(SIZE) }

        drawFinderPattern(baseModules, isFunction, 0, 0)
        drawFinderPattern(baseModules, isFunction, SIZE - 7, 0)
        drawFinderPattern(baseModules, isFunction, 0, SIZE - 7)
        drawAlignmentPattern(baseModules, isFunction, 18, 18)

        // Timing patterns
        for (i in 8 until SIZE - 8) {
            val dark = i % 2 == 0
            setFunctionModule(baseModules, isFunction, 6, i, dark)
            setFunctionModule(baseModules, isFunction, i, 6, dark)
        }
        // Dark module
        setFunctionModule(baseModules, isFunction, 8, SIZE - 8, true)
        // Reserve format info cells
        reserveFormatCells(isFunction)

        // Place data bits in zig-zag order
        val allBits = IntArray(allCodewords.size * 8)
        for (i in allCodewords.indices) {
            val cw = allCodewords[i]
            for (b in 0 until 8) {
                allBits[i * 8 + b] = (cw ushr (7 - b)) and 1
            }
        }
        var dataBitPos = 0
        var upward = true
        var right = SIZE - 1
        while (right >= 1) {
            if (right == 6) right--
            for (vert in 0 until SIZE) {
                val y = if (upward) SIZE - 1 - vert else vert
                for (j in 0 until 2) {
                    val x = right - j
                    if (!isFunction[y][x] && dataBitPos < allBits.size) {
                        baseModules[y][x] = allBits[dataBitPos++] == 1
                    }
                }
            }
            upward = !upward
            right -= 2
        }

        // Select best of 8 masks (minimizing penalty score)
        var bestMask = 0
        var bestPenalty = Int.MAX_VALUE
        var bestGrid = baseModules
        for (mask in 0 until 8) {
            val masked = Array(SIZE) { y ->
                BooleanArray(SIZE) { x ->
                    if (isFunction[y][x]) baseModules[y][x]
                    else baseModules[y][x] xor shouldInvert(mask, x, y)
                }
            }
            drawFormatBits(masked, ecLevel = 0, mask = mask) // EC Level M = 0b00
            val p = penaltyScore(masked)
            if (p < bestPenalty) {
                bestPenalty = p
                bestMask = mask
                bestGrid = masked
            }
        }
        drawFormatBits(bestGrid, ecLevel = 0, mask = bestMask)
        return bestGrid
    }

    private fun setFunctionModule(
        modules: Array<BooleanArray>,
        isFunction: Array<BooleanArray>,
        x: Int,
        y: Int,
        dark: Boolean,
    ) {
        modules[y][x] = dark
        isFunction[y][x] = true
    }

    private fun drawFinderPattern(
        modules: Array<BooleanArray>,
        isFunction: Array<BooleanArray>,
        startX: Int,
        startY: Int,
    ) {
        for (dy in -1..7) {
            for (dx in -1..7) {
                val x = startX + dx
                val y = startY + dy
                if (x in 0 until SIZE && y in 0 until SIZE) {
                    val dist = maxOf(kotlin.math.abs(dx - 3), kotlin.math.abs(dy - 3))
                    val dark = dist != 2 && dist != 4
                    setFunctionModule(modules, isFunction, x, y, dark)
                }
            }
        }
    }

    private fun drawAlignmentPattern(
        modules: Array<BooleanArray>,
        isFunction: Array<BooleanArray>,
        cx: Int,
        cy: Int,
    ) {
        for (dy in -2..2) {
            for (dx in -2..2) {
                val dist = maxOf(kotlin.math.abs(dx), kotlin.math.abs(dy))
                setFunctionModule(modules, isFunction, cx + dx, cy + dy, dist != 1)
            }
        }
    }

    private fun reserveFormatCells(isFunction: Array<BooleanArray>) {
        for (i in 0..8) {
            if (i != 6) {
                isFunction[8][i] = true
                isFunction[i][8] = true
            }
        }
        for (i in SIZE - 8 until SIZE) {
            isFunction[8][i] = true
            isFunction[i][8] = true
        }
    }

    private fun drawFormatBits(modules: Array<BooleanArray>, ecLevel: Int, mask: Int) {
        val data = (ecLevel shl 3) or mask
        var rem = data
        for (i in 0 until 10) {
            rem = (rem shl 1) xor (((rem ushr 9) and 1) * 0x537)
        }
        val bits = ((data shl 10) or rem) xor 0x5412

        // Top-left format copy: vertical (x = 8, y = 0..7) then corner (8, 8) then horizontal (x = 7..0, y = 8)
        for (i in 0..5) modules[i][8] = ((bits ushr i) and 1) != 0
        modules[7][8] = ((bits ushr 6) and 1) != 0
        modules[8][8] = ((bits ushr 7) and 1) != 0
        modules[8][7] = ((bits ushr 8) and 1) != 0
        for (i in 9 until 15) modules[8][14 - i] = ((bits ushr i) and 1) != 0

        // Bottom-left vertical (y = 24..18, bits 0..6), dark module at (8, 17), top-right horizontal (x = 17..24, bits 7..14)
        for (i in 0 until 7) modules[SIZE - 1 - i][8] = ((bits ushr i) and 1) != 0
        modules[SIZE - 8][8] = true
        for (i in 7 until 15) modules[8][SIZE - 15 + i] = ((bits ushr i) and 1) != 0
    }

    private fun shouldInvert(mask: Int, x: Int, y: Int): Boolean = when (mask) {
        0 -> (x + y) % 2 == 0
        1 -> y % 2 == 0
        2 -> x % 3 == 0
        3 -> (x + y) % 3 == 0
        4 -> (x / 3 + y / 2) % 2 == 0
        5 -> (x * y) % 2 + (x * y) % 3 == 0
        6 -> ((x * y) % 2 + (x * y) % 3) % 2 == 0
        7 -> ((x + y) % 2 + (x * y) % 3) % 2 == 0
        else -> false
    }

    private fun computeReedSolomonEc(data: IntArray, degree: Int): IntArray {
        val gen = IntArray(degree)
        gen[degree - 1] = 1
        var root = 1
        for (i in 0 until degree) {
            for (j in 0 until degree) {
                gen[j] = gfMul(gen[j], root)
                if (j + 1 < degree) {
                    gen[j] = gen[j] xor gen[j + 1]
                }
            }
            root = gfMul(root, 0x02)
        }

        val result = IntArray(degree)
        for (b in data) {
            val factor = b xor result[0]
            System.arraycopy(result, 1, result, 0, degree - 1)
            result[degree - 1] = 0
            for (j in 0 until degree) {
                result[j] = result[j] xor gfMul(gen[j], factor)
            }
        }
        return result
    }

    private fun gfMul(x: Int, y: Int): Int {
        var z = 0
        var a = x
        var b = y
        for (i in 0 until 8) {
            if ((b and 1) != 0) z = z xor a
            val hi = a and 0x80
            a = (a shl 1) and 0xFF
            if (hi != 0) a = a xor 0x1D
            b = b ushr 1
        }
        return z
    }

    private fun penaltyScore(modules: Array<BooleanArray>): Int {
        var result = 0
        for (y in 0 until SIZE) {
            var runColor = false
            var runLen = 0
            for (x in 0 until SIZE) {
                if (modules[y][x] == runColor) {
                    runLen++
                    if (runLen == 5) result += 3 else if (runLen > 5) result++
                } else {
                    runColor = modules[y][x]
                    runLen = 1
                }
            }
        }
        for (x in 0 until SIZE) {
            var runColor = false
            var runLen = 0
            for (y in 0 until SIZE) {
                if (modules[y][x] == runColor) {
                    runLen++
                    if (runLen == 5) result += 3 else if (runLen > 5) result++
                } else {
                    runColor = modules[y][x]
                    runLen = 1
                }
            }
        }
        return result
    }
}
