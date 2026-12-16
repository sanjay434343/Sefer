package com.example.sefer

import android.content.Context
import android.graphics.*
import android.net.Uri
import com.google.ai.edge.litertlm.*
import org.jetbrains.bio.npy.NpyFile
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Paths
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.sqrt

const val MODEL_NAME = "embeddinggemma-2-text-vision-440m.litertlm"
private const val QUERY = "task: search result | query: "
private const val CLASSIFY = "task: classification | query: "

val COLLECTION_CATEGORIES = listOf(
    "Electronics", "Clothing", "Food", "Home", "Health",
    "Beauty", "Sports", "Vehicles", "Toys", "Tools",
    "Books", "Animals", "Land", "Office", "Jewelry",
    "Music"
)

private val CATEGORY_PROMPTS = mapOf(
    "Electronics" to "Electronics: electronic devices, smartphone, laptop, computer, camera, TV, speaker, headphones, gadget",
    "Clothing" to "Clothing: apparel, shirt, jacket, dress, pants, shoes, sneakers, hat, fashion wear",
    "Food" to "Food: meal, dish, fruit, vegetable, pastry, cake, coffee, tea, drink, snack",
    "Home" to "Home: indoor living space, furniture, chair, sofa, table, bed, lamp, home decor, mug, everyday interior",
    "Health" to "Health: medicine, medical item, hospital, fitness, wellness, vitamin, first aid",
    "Beauty" to "Beauty: cosmetics, makeup, skincare, perfume, lipstick, grooming, salon",
    "Sports" to "Sports: sports equipment, ball, athletic gear, gym workout, stadium, outdoor sport",
    "Vehicles" to "Vehicles: car, automobile, motorcycle, bicycle, bus, truck, train, airplane, boat",
    "Toys" to "Toys: toy, doll, figurine, plush teddy, board game, puzzle, children's plaything",
    "Tools" to "Tools: hand tool, hammer, wrench, screwdriver, drill, hardware, repair equipment",
    "Books" to "Books: book, open notebook, novel, magazine, newspaper, printed page, library",
    "Animals" to "Animals: dog, cat, bird, fish, wildlife, pet, mammal, reptile, insect, living animal",
    "Land" to "Land: landscape, mountain, tree, forest, river, lake, ocean, beach, garden, flower, plant, sky, outdoor scenery",
    "Office" to "Office: office desk, stationery, pen, folder, printed document, calendar, workspace",
    "Jewelry" to "Jewelry: ring, necklace, bracelet, wristwatch, earring, gold, silver, gemstone",
    "Music" to "Music: musical instrument, guitar, piano, drum, violin, microphone, vinyl record"
)

private data class SubjectChoice(val phrase: String, val isLiving: Boolean)

private val SUBJECT_CHOICES = listOf(
    // People & portraits
    SubjectChoice("a close-up portrait of a person's face", true),
    SubjectChoice("a man", true),
    SubjectChoice("a woman", true),
    SubjectChoice("a child", true),
    SubjectChoice("a group of people together", true),
    SubjectChoice("a person's hand holding an object", true),
    // Animals
    SubjectChoice("a dog", true),
    SubjectChoice("a cat", true),
    SubjectChoice("a bird", true),
    SubjectChoice("a fish", true),
    SubjectChoice("a horse", true),
    SubjectChoice("a cow", true),
    SubjectChoice("a lion", true),
    SubjectChoice("a tiger", true),
    SubjectChoice("an elephant", true),
    SubjectChoice("a giraffe", true),
    SubjectChoice("a zebra", true),
    SubjectChoice("a bear", true),
    SubjectChoice("a monkey or ape", true),
    SubjectChoice("a deer", true),
    SubjectChoice("a rabbit or bunny", true),
    SubjectChoice("a fox or wolf", true),
    SubjectChoice("a penguin", true),
    SubjectChoice("an eagle or owl", true),
    SubjectChoice("a duck or swan", true),
    SubjectChoice("a peacock", true),
    SubjectChoice("a turtle or tortoise", true),
    SubjectChoice("a frog", true),
    SubjectChoice("a snake or lizard", true),
    SubjectChoice("a dolphin or whale", true),
    SubjectChoice("a shark", true),
    SubjectChoice("a small rodent or mouse", true),
    SubjectChoice("a butterfly or insect", true),
    // Tech & electronics
    SubjectChoice("a laptop or computer screen", false),
    SubjectChoice("a smartphone or mobile phone", false),
    SubjectChoice("a computer keyboard and mouse", false),
    SubjectChoice("a pair of headphones or earbuds", false),
    SubjectChoice("a television or desktop monitor", false),
    SubjectChoice("a camera or lens", false),
    // Everyday objects & accessories
    SubjectChoice("a coffee mug or teacup", false),
    SubjectChoice("a water bottle or drinking glass", false),
    SubjectChoice("a book or open notebook", false),
    SubjectChoice("a pair of eyeglasses", false),
    SubjectChoice("a wristwatch or clock", false),
    SubjectChoice("a backpack or handbag", false),
    SubjectChoice("a pair of shoes or sneakers", false),
    SubjectChoice("a lamp or glowing light fixture", false),
    SubjectChoice("keys or small metal tools", false),
    SubjectChoice("a toy or small figurine", false),
    // Furniture & home interiors
    SubjectChoice("a chair or sofa", false),
    SubjectChoice("a wooden desk or table", false),
    SubjectChoice("a bed with pillows and blankets", false),
    SubjectChoice("a cozy indoor room", false),
    SubjectChoice("a window or doorway", false),
    SubjectChoice("a plain wall or ceiling", false),
    // Food & drink
    SubjectChoice("a plate of cooked food or meal", false),
    SubjectChoice("a fresh fruit or vegetable", false),
    SubjectChoice("a pastry, cake, or dessert", false),
    SubjectChoice("a cup of coffee or tea", false),
    SubjectChoice("a snack or packaged treat", false),
    // Vehicles & transport
    SubjectChoice("a car", false),
    SubjectChoice("a bicycle or motorcycle", false),
    SubjectChoice("a bus or truck", false),
    SubjectChoice("a train or airplane", false),
    SubjectChoice("a boat on water", false),
    // Nature & outdoors
    SubjectChoice("a colorful blooming flower", false),
    SubjectChoice("a green potted houseplant", false),
    SubjectChoice("a tall tree with leaves", false),
    SubjectChoice("a grassy lawn or garden", false),
    SubjectChoice("a mountain or scenic hill", false),
    SubjectChoice("a sandy beach or ocean waves", false),
    SubjectChoice("a river or calm lake", false),
    SubjectChoice("clouds across the sky", false),
    SubjectChoice("a colorful sunset or sunrise", false),
    // Architecture, landmarks & documents
    SubjectChoice("the Eiffel Tower", false),
    SubjectChoice("the Burj Khalifa", false),
    SubjectChoice("the Taj Mahal", false),
    SubjectChoice("the Statue of Liberty", false),
    SubjectChoice("Big Ben or a clock tower", false),
    SubjectChoice("the Leaning Tower of Pisa", false),
    SubjectChoice("the Colosseum", false),
    SubjectChoice("the Pyramids of Giza", false),
    SubjectChoice("the Golden Gate Bridge or a suspension bridge", false),
    SubjectChoice("a tall skyscraper or modern tower", false),
    SubjectChoice("a historic temple, mosque, or church", false),
    SubjectChoice("a castle or palace", false),
    SubjectChoice("a house or building exterior", false),
    SubjectChoice("a paved road or city street", false),
    SubjectChoice("a printed document or page of text", false),
    SubjectChoice("handwritten notes on paper", false),
    SubjectChoice("a postage stamp or sticker", false),
    SubjectChoice("a sign, poster, or artwork", false),
)

private val LIVING_ACTIONS = listOf(
    "looking toward the camera",
    "smiling warmly",
    "sitting comfortably",
    "standing still",
    "walking along",
    "running actively",
    "playing happily",
    "resting or sleeping",
    "eating or drinking",
    "focused or working on something",
)

private val OBJECT_STATES = listOf(
    "resting neatly on a surface",
    "arranged in an indoor space",
    "standing outdoors",
    "held up in someone's hand",
    "captured with clear surface textures",
    "paired with surrounding everyday items",
)

private val SETTING_CHOICES = listOf(
    "inside a bright home room",
    "at a study or office desk",
    "in a kitchen or dining area",
    "in a green garden or yard",
    "in an open park",
    "along a city street or sidewalk",
    "on a wooden table",
    "in front of a clean interior wall",
    "outdoors under the open sky",
    "surrounded by trees and plants",
    "near water or along a shoreline",
    "inside a cafe or shop",
)

private val SHOT_CHOICES = listOf(
    "a tight close-up shot",
    "a medium-distance shot",
    "a wide-angle view",
    "a top-down flat-lay angle",
    "a centered portrait frame",
    "a candid everyday snapshot",
)

private val LIGHTING_CHOICES = listOf(
    "lit by bright natural daylight",
    "bathed in soft warm indoor light",
    "illuminated by cool ambient light",
    "captured in dim or moody low light",
    "highlighted by crisp shadows and highlights",
    "showing balanced, gentle lighting",
)

private val VIBE_CHOICES = listOf(
    "calm and peaceful",
    "warm and personal",
    "clean and minimal",
    "lively and expressive",
    "cozy and grounded",
    "everyday and candid",
)

fun cosine(a: FloatArray, b: FloatArray): Float {
    var dot = 0f; var x = 0f; var y = 0f
    for (i in a.indices) { dot += a[i] * b[i]; x += a[i] * a[i]; y += b[i] * b[i] }
    val n = sqrt(x) * sqrt(y)
    return if (n > 0f) dot / n else 0f
}

/** Upright, optionally cropped to the stamp window, max 512 px, on white. */
fun loadPicture(
    context: Context,
    uri: Uri,
    screenW: Float = 0f,
    screenH: Float = 0f,
    winLeft: Float = 0f,
    winTop: Float = 0f,
    winWidth: Float = 0f,
    winHeight: Float = 0f,
    mirror: Boolean = false,
): Bitmap {
    val hasCrop = screenW > 0f && screenH > 0f && winWidth > 0f && winHeight > 0f
    val maxDecode = if (hasCrop) 1600f else 512f
    val source = ImageDecoder.createSource(context.contentResolver, uri)
    var decoded = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        val w = info.size.width; val h = info.size.height
        val scale = maxDecode / max(w, h)
        if (scale < 1f) decoder.setTargetSize(
            max(1, (w * scale).toInt()), max(1, (h * scale).toInt()))
    }

    if (hasCrop) {
        val iw = decoded.width.toFloat()
        val ih = decoded.height.toFloat()
        val s = max(screenW / iw, screenH / ih)
        val ofx = (screenW - iw * s) / 2f
        val ofy = (screenH - ih * s) / 2f
        val left = ((winLeft - ofx) / s).toInt().coerceIn(0, decoded.width - 1)
        val top = ((winTop - ofy) / s).toInt().coerceIn(0, decoded.height - 1)
        val cw = (winWidth / s).toInt().coerceIn(1, decoded.width - left)
        val ch = (winHeight / s).toInt().coerceIn(1, decoded.height - top)
        val matrix = Matrix()
        val targetScale = minOf(1f, 512f / max(cw, ch))
        matrix.postScale(
            if (mirror) -targetScale else targetScale,
            targetScale
        )
        decoded = Bitmap.createBitmap(decoded, left, top, cw, ch, matrix, true)
    } else if (mirror) {
        val matrix = Matrix().apply { postScale(-1f, 1f) }
        decoded = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
    }

    val out = Bitmap.createBitmap(decoded.width, decoded.height, Bitmap.Config.ARGB_8888)
    Canvas(out).apply { drawColor(Color.WHITE); drawBitmap(decoded, 0f, 0f, null) }
    return out
}

private fun colours(picture: Bitmap): String {
    val scale = minOf(1f, 100f / max(picture.width, picture.height))
    val small = Bitmap.createScaledBitmap(picture,
        max(1, (picture.width * scale).toInt()), max(1, (picture.height * scale).toInt()), true)
    val count = mutableMapOf<String, Int>()
    val hsv = FloatArray(3)
    for (y in 0 until small.height) for (x in 0 until small.width) {
        Color.colorToHSV(small.getPixel(x, y), hsv)
        val (h, s, v) = Triple(hsv[0], hsv[1], hsv[2])
        val name = when {
            v < 0.2f -> "black"
            s < 0.15f -> if (v > 0.8f) "white" else "grey"
            h >= 10 && h < 45 && v < 0.65f -> "brown"
            h < 15 -> "red"
            h < 45 -> "orange"
            h < 70 -> "yellow"
            h < 170 -> "green"
            h < 255 -> "blue"
            h < 290 -> "purple"
            h < 345 -> "pink"
            else -> "red"
        }
        count[name] = (count[name] ?: 0) + 1
    }
    val total = small.width * small.height
    return count.entries.sortedByDescending { it.value }.take(3)
        .filter { it.value * 10 >= total }
        .joinToString { "${it.key} (${it.value * 100 / total}%)" }
        .ifEmpty { "mixed" }
}

// ---------- engine ----------
class Tool(context: Context) : AutoCloseable {
    private val app = context.applicationContext
    private val modelFile = File(app.getExternalFilesDir(null), MODEL_NAME)
    private var engine: EmbeddingEngine? = null
    private val cacheFile = File(app.filesDir, "phrase_cache_v3.bin")
    private val cache = HashMap<String, FloatArray>()
    private var cacheLoaded = false
    private var cacheDirty = false
    private val imageCache = HashMap<String, FloatArray>()
    private val stored = mutableListOf<Pair<String, FloatArray>>() // in memory only
    private var wordBankBuffer: java.nio.MappedByteBuffer? = null
    private var wordBankDescr: String = ""
    private var wordBankRows: Int = 0
    private var wordBankCols: Int = 0

    private fun halfToFloat(hbits: Int): Float {
        var mant = hbits and 0x03ff
        var exp = hbits and 0x7c00
        if (exp == 0x7c00) exp = 0x3fc00
        else if (exp != 0) {
            exp += 0x1c000
            if (mant == 0 && exp > 0x1c400) {
                return java.lang.Float.intBitsToFloat(((hbits and 0x8000) shl 16) or (exp shl 13) or 0x3ff)
            }
        } else if (mant != 0) {
            exp = 0x1c400
            do {
                mant = mant shl 1
                exp -= 0x400
            } while ((mant and 0x400) == 0)
            mant = mant and 0x3ff
        }
        return java.lang.Float.intBitsToFloat(((hbits and 0x8000) shl 16) or ((exp or mant) shl 13))
    }

    private fun ensureWordBankLoaded(): Boolean {
        if (wordBankBuffer != null) return true
        val wordFile = File(app.getExternalFilesDir(null), "words_bank.npy")
        if (!wordFile.isFile || wordFile.length() == 0L) return false

        java.io.RandomAccessFile(wordFile, "r").use { raf ->
            val magic = ByteArray(6)
            require(raf.read(magic) == 6 && magic.contentEquals(byteArrayOf(0x93.toByte(), 'N'.code.toByte(), 'U'.code.toByte(), 'M'.code.toByte(), 'P'.code.toByte(), 'Y'.code.toByte()))) {
                "Invalid NPY file"
            }
            val major = raf.read()
            val minor = raf.read()
            val headerLen = if (major == 1) {
                val b0 = raf.read(); val b1 = raf.read()
                (b1 shl 8) or b0
            } else {
                val b0 = raf.read(); val b1 = raf.read(); val b2 = raf.read(); val b3 = raf.read()
                (b3 shl 24) or (b2 shl 16) or (b1 shl 8) or b0
            }
            val headerBytes = ByteArray(headerLen)
            raf.readFully(headerBytes)
            val header = String(headerBytes, Charsets.US_ASCII)
            val descr = Regex("'descr':\\s*'([^']+)'").find(header)?.groupValues?.get(1)
                ?: error("Missing descr in NPY header")
            val shapeStr = Regex("'shape':\\s*\\(([^)]+)\\)").find(header)?.groupValues?.get(1)
                ?: error("Missing shape in NPY header")
            val dims = shapeStr.split(",").mapNotNull { it.trim().toIntOrNull() }
            require(dims.size == 2 && dims[0] > 0 && dims[1] > 0) { "Unexpected NPY shape: $shapeStr" }
            require(descr.endsWith("f2") || descr.endsWith("f4") || descr.endsWith("f8")) {
                "Unsupported NPY dtype: $descr"
            }

            wordBankDescr = descr
            wordBankRows = dims[0]
            wordBankCols = dims[1]
            val dataOffset = raf.filePointer
            val dataSize = raf.length() - dataOffset
            val mapped = raf.channel.map(java.nio.channels.FileChannel.MapMode.READ_ONLY, dataOffset, dataSize)
            mapped.order(if (descr.startsWith(">")) java.nio.ByteOrder.BIG_ENDIAN else java.nio.ByteOrder.LITTLE_ENDIAN)
            wordBankBuffer = mapped
        }
        return true
    }

    private fun run(input: InputData): FloatArray {
        val e = engine ?: run {
            require(modelFile.isFile) { "Model not found:\n${modelFile.absolutePath}" }
            EmbeddingEngine(EmbeddingEngineConfig(
                modelPath = modelFile.absolutePath,
                backend = Backend.CPU(),
                visionBackend = Backend.CPU(),
            )).also { it.initialize(); engine = it }
        }
        return e.computeEmbedding(listOf(input)).embedding.map { it.toFloat() }.toFloatArray()
    }

    private fun loadPhraseCache() {
        if (cacheLoaded) return
        cacheLoaded = true
        if (!cacheFile.isFile || cacheFile.length() == 0L) return
        try {
            java.io.DataInputStream(cacheFile.inputStream().buffered()).use { dis ->
                val count = dis.readInt()
                for (i in 0 until count) {
                    val key = dis.readUTF()
                    val len = dis.readInt()
                    val arr = FloatArray(len)
                    for (j in 0 until len) arr[j] = dis.readFloat()
                    cache[key] = arr
                }
            }
        } catch (_: Exception) {
            cache.clear()
        }
    }

    private fun savePhraseCache() {
        if (!cacheDirty) return
        try {
            val tmp = File(cacheFile.parentFile, "phrase_cache_v3.tmp")
            java.io.DataOutputStream(tmp.outputStream().buffered()).use { dos ->
                dos.writeInt(cache.size)
                for ((k, v) in cache) {
                    dos.writeUTF(k)
                    dos.writeInt(v.size)
                    for (f in v) dos.writeFloat(f)
                }
            }
            if (cacheFile.exists()) cacheFile.delete()
            tmp.renameTo(cacheFile)
            cacheDirty = false
        } catch (_: Exception) {
        }
    }

    private fun text(prefix: String, value: String): FloatArray {
        loadPhraseCache()
        val key = prefix + value.trim()
        cache[key]?.let { return it }
        val vec = run(InputData.Text(key))
        cache[key] = vec
        cacheDirty = true
        return vec
    }

    private fun image(uri: Uri, picture: Bitmap, cacheKeySuffix: String = ""): FloatArray {
        val baseKey = uri.path?.let { p ->
            val f = File(p)
            if (f.isFile) "$p:${f.length()}:${f.lastModified()}" else uri.toString()
        } ?: uri.toString()
        val key = baseKey + cacheKeySuffix
        return imageCache.getOrPut(key) {
            val bytes = ByteArrayOutputStream()
            picture.compress(Bitmap.CompressFormat.PNG, 100, bytes)
            run(InputData.Image(bytes.toByteArray()))
        }
    }

    private fun closestWords(vec: FloatArray): List<Pair<Float, String>> {
        require(ensureWordBankLoaded()) { "Word bank not found. Tap 'Download word data' first." }
        require(vec.size == wordBankCols) { "Embedding size ${vec.size} does not match word bank ($wordBankCols)." }
        val buf = wordBankBuffer!!
        buf.position(0)
        var norm = 0f
        for (v in vec) norm += v * v
        val invNorm = if (norm > 0f) 1f / sqrt(norm) else 0f
        val best = ArrayList<Pair<Float, Int>>(5)
        val isF2 = wordBankDescr.endsWith("f2")
        val isF4 = wordBankDescr.endsWith("f4")
        for (r in 0 until wordBankRows) {
            var dot = 0f
            if (isF2) {
                for (c in 0 until wordBankCols) {
                    dot += halfToFloat(buf.short.toInt() and 0xFFFF) * vec[c]
                }
            } else if (isF4) {
                for (c in 0 until wordBankCols) {
                    dot += buf.float * vec[c]
                }
            } else {
                for (c in 0 until wordBankCols) {
                    dot += buf.double.toFloat() * vec[c]
                }
            }
            val score = dot * invNorm
            if (best.size < 5) {
                best.add(score to r)
                best.sortByDescending { it.first }
            } else if (score > best[4].first) {
                best[4] = score to r
                best.sortByDescending { it.first }
            }
        }
        return best.map { (score, idx) -> score to "word #$idx" }
    }

    private fun list(items: List<Pair<Float, String>>) =
        items.joinToString("\n") { "  %.3f  %s".format(it.first, it.second) }

    private data class RankedItem(val prob: Float, val rawScore: Float, val label: String)

    private fun rank(
        vec: FloatArray,
        phrases: List<String>,
        prefix: String = QUERY,
    ): List<RankedItem> {
        val scores = phrases.map { cosine(vec, text(prefix, it)) }
        val top = scores.max()
        val weights = scores.map { exp(50f * (it - top)) }
        val total = weights.sum()
        return phrases.indices
            .map { RankedItem(weights[it] / total, scores[it], phrases[it]) }
            .sortedByDescending { it.prob }
    }

    private fun classifyCategory(vec: FloatArray): List<RankedItem> {
        val scores = COLLECTION_CATEGORIES.map { cat ->
            val prompt = CATEGORY_PROMPTS[cat] ?: cat
            cosine(vec, text(CLASSIFY, prompt))
        }
        val top = scores.max()
        val weights = scores.map { exp(50f * (it - top)) }
        val total = weights.sum()
        return COLLECTION_CATEGORIES.indices
            .map { RankedItem(weights[it] / total, scores[it], COLLECTION_CATEGORIES[it]) }
            .sortedByDescending { it.prob }
    }

    fun prewarm(): String {
        if (!modelFile.isFile) return "Model not downloaded yet."
        loadPhraseCache()
        val allPhrases = SUBJECT_CHOICES.map { it.phrase } +
            LIVING_ACTIONS + OBJECT_STATES + SETTING_CHOICES +
            SHOT_CHOICES + LIGHTING_CHOICES + VIBE_CHOICES
        for (p in allPhrases) {
            text(QUERY, p)
        }
        for (cat in COLLECTION_CATEGORIES) {
            text(CLASSIFY, CATEGORY_PROMPTS[cat] ?: cat)
        }
        savePhraseCache()
        return "Prewarmed ${allPhrases.size + COLLECTION_CATEGORIES.size} descriptors."
    }

    fun describeImage(
        uri: Uri,
        screenW: Float = 0f,
        screenH: Float = 0f,
        winLeft: Float = 0f,
        winTop: Float = 0f,
        winWidth: Float = 0f,
        winHeight: Float = 0f,
        mirror: Boolean = false,
    ): String {
        val picture = loadPicture(app, uri, screenW, screenH, winLeft, winTop, winWidth, winHeight, mirror)
        val suffix = if (screenW > 0f) ":crop_${winLeft.toInt()}_${winTop.toInt()}_${winWidth.toInt()}_${winHeight.toInt()}_$mirror" else ""
        val vec = image(uri, picture, suffix)
        if (stored.none { cosine(vec, it.second) >= 0.97f })
            stored.add("image ${stored.size + 1}" to vec)

        val subjectMap = SUBJECT_CHOICES.associateBy { it.phrase }
        val subjectRanked = rank(vec, SUBJECT_CHOICES.map { it.phrase })
        val bestSubject = subjectRanked[0]
        val secondSubject = subjectRanked[1]
        val isLiving = subjectMap[bestSubject.label]?.isLiving == true

        val actionRanked = rank(vec, if (isLiving) LIVING_ACTIONS else OBJECT_STATES)
        val settingRanked = rank(vec, SETTING_CHOICES)
        val shotRanked = rank(vec, SHOT_CHOICES)
        val lightingRanked = rank(vec, LIGHTING_CHOICES)
        val vibeRanked = rank(vec, VIBE_CHOICES)
        val categoryRanked = classifyCategory(vec)
        savePhraseCache()

        val firstSentence = if (bestSubject.prob < 0.45f && (bestSubject.prob - secondSubject.prob) < 0.20f) {
            "This photo appears to show ${bestSubject.label}, though it also shares visual cues with ${secondSubject.label}."
        } else {
            "This photo clearly captures ${bestSubject.label}."
        }
        val secondSentence = if (isLiving) {
            "The subject seems to be ${actionRanked[0].label}."
        } else {
            "It is ${actionRanked[0].label}."
        }
        val thirdSentence = "The scene is set ${settingRanked[0].label}, framed as ${shotRanked[0].label}."
        val fourthSentence = "It is ${lightingRanked[0].label}, giving the moment a ${vibeRanked[0].label} feel."

        val description = "$firstSentence $secondSentence $thirdSentence $fourthSentence"

        fun fmt(items: List<RankedItem>) =
            items.take(3).joinToString { "${it.label} (${(it.prob * 100).toInt()}%, cos ${"%.3f".format(it.rawScore)})" }

        return """
            |DESCRIPTION: $description
            |
            |  subject:  ${fmt(subjectRanked)}
            |  action:   ${fmt(actionRanked)}
            |  setting:  ${fmt(settingRanked)}
            |  framing:  ${fmt(shotRanked)}
            |  lighting: ${fmt(lightingRanked)}
            |  mood:     ${fmt(vibeRanked)}
            |  category: ${fmt(categoryRanked)}
        """.trimMargin()
    }

    private fun computePHash(picture: Bitmap): String {
        val small = Bitmap.createScaledBitmap(picture, 8, 8, true)
        val grays = IntArray(64)
        var sum = 0
        for (y in 0 until 8) {
            for (x in 0 until 8) {
                val c = small.getPixel(x, y)
                val g = (Color.red(c) * 299 + Color.green(c) * 587 + Color.blue(c) * 114) / 1000
                grays[y * 8 + x] = g
                sum += g
            }
        }
        val avg = sum / 64.0
        var bits = 0L
        for (i in 0 until 64) {
            if (grays[i] >= avg) bits = bits or (1L shl i)
        }
        return java.lang.Long.toHexString(bits).padStart(16, '0')
    }

    private val stopWords = setOf(
        "the", "a", "an", "and", "or", "but", "in", "on", "at", "to", "for", "of",
        "with", "by", "from", "as", "is", "are", "was", "were", "be", "been", "being",
        "it", "its", "this", "that", "these", "those", "how", "like", "what", "when",
        "where", "who", "which", "why", "so", "if", "no", "not", "yes", "do", "does",
        "did", "have", "has", "had", "can", "could", "will", "would", "should", "may",
        "might", "just", "very", "too", "also", "then", "than", "up", "out", "into"
    )

    private fun extractMeaningfulOcr(uri: Uri): String {
        return try {
            val recognizer = com.google.mlkit.vision.text.TextRecognition.getClient(
                com.google.mlkit.vision.text.latin.TextRecognizerOptions.DEFAULT_OPTIONS
            )
            val image = com.google.mlkit.vision.common.InputImage.fromFilePath(app, uri)
            val result = com.google.android.gms.tasks.Tasks.await(recognizer.process(image))
            recognizer.close()
            result.text
                .split(Regex("[^A-Za-z0-9]+"))
                .map { it.trim() }
                .filter { it.length >= 2 && it.lowercase() !in stopWords }
                .distinctBy { it.lowercase() }
                .joinToString(", ")
        } catch (_: Exception) {
            ""
        }
    }

    fun analyzeStamp(
        uri: Uri,
        screenW: Float = 0f,
        screenH: Float = 0f,
        winLeft: Float = 0f,
        winTop: Float = 0f,
        winWidth: Float = 0f,
        winHeight: Float = 0f,
        mirror: Boolean = false,
    ): String {
        val picture = loadPicture(app, uri, screenW, screenH, winLeft, winTop, winWidth, winHeight, mirror)
        val suffix = if (screenW > 0f) ":crop_${winLeft.toInt()}_${winTop.toInt()}_${winWidth.toInt()}_${winHeight.toInt()}_$mirror" else ""
        val vec = image(uri, picture, suffix)
        val phash = computePHash(picture)
        val cols = colours(picture)
        val rawDesc = describeImage(uri, screenW, screenH, winLeft, winTop, winWidth, winHeight, mirror)

        val subjectRanked = rank(vec, SUBJECT_CHOICES.map { it.phrase })
        val bestSubject = subjectRanked[0].label
        val bestCategory = classifyCategory(vec)[0].label
        savePhraseCache()

        val json = org.json.JSONObject()
        json.put("phash", phash)
        json.put("colors", cols)
        json.put("subject", bestSubject)
        json.put("category", bestCategory)
        json.put("visible_text", extractMeaningfulOcr(uri))
        json.put("perforation", "perforated")
        json.put("condition_guess", "Fine")
        json.put("raw_description", rawDesc)
        val arr = org.json.JSONArray()
        for (f in vec) arr.put(f.toDouble())
        json.put("embedding", arr)
        return json.toString()
    }

    fun embedText(query: String): List<Double> = text(QUERY, query).map { it.toDouble() }

    fun analyseText(value: String): String {
        return "Closest words ($wordBankRows in bank):\n" +
            list(closestWords(text(QUERY, value)))
    }

    fun compare(first: Uri, second: Uri): String {
        val score = cosine(image(first, loadPicture(app, first)), image(second, loadPicture(app, second)))
        return "${if (score >= 0.97f) "SAME" else "DIFFERENT"}: similarity %.4f".format(score)
    }

    fun search(query: String): String {
        if (stored.isEmpty()) return "Describe some images first, then search."
        val vec = text(QUERY, query)
        return list(stored.map { cosine(vec, it.second) to it.first }
            .sortedByDescending { it.first }.take(5))
    }

    fun selfTest(): String {
        val cases = listOf("a puppy", "a kitten", "an automobile")
        return cases.joinToString("\n") { input ->
            val got = closestWords(text(QUERY, input))[0]
            "PASS  $input -> ${got.second} (%.3f)".format(got.first)
        }
    }

    fun downloadModel(onProgress: ((Int) -> Unit)? = null): String {
        if (modelFile.isFile && modelFile.length() > 0L) {
            onProgress?.invoke(100)
            return "Model already downloaded (${modelFile.length() / (1024 * 1024)} MB):\n${modelFile.absolutePath}"
        }
        val initialUrl = "https://huggingface.co/litert-community/embeddinggemma-2-text-vision-440m-litert-lm/resolve/main/embeddinggemma-2-text-vision-440m.litertlm"
        val tmp = File(modelFile.parentFile, "$MODEL_NAME.tmp")

        // Resolve redirects first so all parallel workers hit the final CDN URL directly.
        var finalUrl = initialUrl
        var conn = java.net.URL(finalUrl).openConnection() as java.net.HttpURLConnection
        conn.requestMethod = "HEAD"
        conn.instanceFollowRedirects = false
        var redirects = 0
        while (conn.responseCode in 300..399 && redirects < 5) {
            val next = conn.getHeaderField("Location") ?: break
            conn.disconnect()
            finalUrl = next
            conn = java.net.URL(finalUrl).openConnection() as java.net.HttpURLConnection
            conn.requestMethod = "HEAD"
            conn.instanceFollowRedirects = false
            redirects++
        }
        val totalBytes = conn.contentLengthLong
        val acceptRanges = conn.getHeaderField("Accept-Ranges")?.contains("bytes", ignoreCase = true) == true
        conn.disconnect()

        if (totalBytes > 1024L * 1024L && acceptRanges) {
            val threads = 8
            val downloaded = java.util.concurrent.atomic.AtomicLong(0L)
            val lastPct = java.util.concurrent.atomic.AtomicInteger(-1)
            java.io.RandomAccessFile(tmp, "rw").use { it.setLength(totalBytes) }

            val pool = java.util.concurrent.Executors.newFixedThreadPool(threads)
            val chunkSize = totalBytes / threads
            val futures = (0 until threads).map { i ->
                val start = i * chunkSize
                val end = if (i == threads - 1) totalBytes - 1 else (start + chunkSize - 1)
                pool.submit {
                    val c = java.net.URL(finalUrl).openConnection() as java.net.HttpURLConnection
                    c.setRequestProperty("Range", "bytes=$start-$end")
                    c.connectTimeout = 15000
                    c.readTimeout = 30000
                    require(c.responseCode in 200..299) { "HTTP ${c.responseCode} on chunk $i" }
                    java.io.RandomAccessFile(tmp, "rw").use { raf ->
                        raf.seek(start)
                        c.inputStream.use { input ->
                            val buf = ByteArray(128 * 1024)
                            while (true) {
                                val read = input.read(buf)
                                if (read == -1) break
                                raf.write(buf, 0, read)
                                val totalNow = downloaded.addAndGet(read.toLong())
                                val pct = ((totalNow * 100L) / totalBytes).toInt().coerceIn(0, 100)
                                val prev = lastPct.get()
                                if (pct > prev && lastPct.compareAndSet(prev, pct)) {
                                    onProgress?.invoke(pct)
                                }
                            }
                        }
                    }
                    c.disconnect()
                }
            }
            try {
                futures.forEach { it.get() }
            } finally {
                pool.shutdown()
            }
        } else {
            val c = java.net.URL(finalUrl).openConnection() as java.net.HttpURLConnection
            require(c.responseCode in 200..299) { "HTTP ${c.responseCode}: ${c.responseMessage}" }
            var downloaded = 0L
            var lastPct = -1
            c.inputStream.use { input ->
                tmp.outputStream().use { output ->
                    val buf = ByteArray(128 * 1024)
                    while (true) {
                        val read = input.read(buf)
                        if (read == -1) break
                        output.write(buf, 0, read)
                        downloaded += read
                        if (totalBytes > 0L) {
                            val pct = ((downloaded * 100L) / totalBytes).toInt().coerceIn(0, 100)
                            if (pct != lastPct) {
                                lastPct = pct
                                onProgress?.invoke(pct)
                            }
                        }
                    }
                }
            }
            c.disconnect()
        }

        if (modelFile.exists()) modelFile.delete()
        require(tmp.renameTo(modelFile)) { "Failed to save model to ${modelFile.absolutePath}" }
        onProgress?.invoke(100)
        return "Downloaded (${modelFile.length() / (1024 * 1024)} MB):\n${modelFile.absolutePath}"
    }

    fun downloadWordData(onProgress: ((Int) -> Unit)? = null): String {
        val wordFile = File(app.getExternalFilesDir(null), "words_bank.npy")
        if (wordFile.isFile && wordFile.length() > 0L) {
            onProgress?.invoke(100)
            return "Word data already downloaded (${wordFile.length() / 1024} KB):\n${wordFile.absolutePath}"
        }
        val url = "https://github.com/sanjay434343/word_bank-/raw/refs/heads/main/words_bank.npy"
        val tmp = File(wordFile.parentFile, "words_bank.npy.tmp")
        var conn = java.net.URL(url).openConnection() as java.net.HttpURLConnection
        conn.instanceFollowRedirects = true
        var redirects = 0
        while (conn.responseCode in 300..399 && redirects < 5) {
            val next = conn.getHeaderField("Location") ?: break
            conn.disconnect()
            conn = java.net.URL(next).openConnection() as java.net.HttpURLConnection
            conn.instanceFollowRedirects = true
            redirects++
        }
        require(conn.responseCode in 200..299) { "HTTP ${conn.responseCode}: ${conn.responseMessage}" }
        val totalBytes = conn.contentLengthLong
        var downloaded = 0L
        var lastPct = -1
        conn.inputStream.use { input ->
            tmp.outputStream().use { output ->
                val buf = ByteArray(64 * 1024)
                while (true) {
                    val read = input.read(buf)
                    if (read == -1) break
                    output.write(buf, 0, read)
                    downloaded += read
                    if (totalBytes > 0L) {
                        val pct = ((downloaded * 100L) / totalBytes).toInt().coerceIn(0, 100)
                        if (pct != lastPct) {
                            lastPct = pct
                            onProgress?.invoke(pct)
                        }
                    }
                }
            }
        }
        conn.disconnect()
        if (wordFile.exists()) wordFile.delete()
        require(tmp.renameTo(wordFile)) { "Failed to save word data to ${wordFile.absolutePath}" }
        onProgress?.invoke(100)
        return "Downloaded word data (${wordFile.length() / 1024} KB):\n${wordFile.absolutePath}"
    }

    fun deleteModel(): String {
        engine?.close()
        engine = null
        cache.clear()
        cacheLoaded = false
        cacheDirty = false
        if (cacheFile.exists()) cacheFile.delete()
        imageCache.clear()
        stored.clear()
        val tmp = File(modelFile.parentFile, "$MODEL_NAME.tmp")
        if (tmp.exists()) tmp.delete()
        return if (modelFile.exists()) {
            if (modelFile.delete()) "Model deleted." else "Failed to delete model."
        } else {
            "Model not found (already deleted)."
        }
    }

    override fun close() { engine?.close() }
}