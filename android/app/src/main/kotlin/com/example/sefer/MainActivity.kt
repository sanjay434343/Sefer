package com.example.sefer

import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private lateinit var tool: Tool
    private lateinit var synth: StampSynth
    private lateinit var compressor: ImageCompressionService
    private val worker = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var progressSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tool = Tool(this)
        synth = StampSynth(this)
        compressor = ImageCompressionService(this)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.sefer/download_progress")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    progressSink = events
                }

                override fun onCancel(arguments: Any?) {
                    progressSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.sefer/security")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "inspectDevice" -> {
                        worker.execute {
                            try {
                                val report = SecurityGuard.inspect(this)
                                mainHandler.post { result.success(report) }
                            } catch (e: Exception) {
                                mainHandler.post { result.error("SECURITY_ERROR", e.message, null) }
                            }
                        }
                    }
                    "setSecureScreen" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        mainHandler.post {
                            SecurityGuard.setSecureScreen(this, enabled)
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.sefer/embedding")
            .setMethodCallHandler { call, result ->
                fun runJob(job: () -> String) {
                    worker.execute {
                        val start = System.currentTimeMillis()
                        try {
                            val out = job() + "\n\nTook ${System.currentTimeMillis() - start} ms"
                            mainHandler.post { result.success(out) }
                        } catch (e: Exception) {
                            mainHandler.post { result.error("EMBEDDING_ERROR", e.message, null) }
                        }
                    }
                }

                when (call.method) {
                    "downloadModel" -> runJob {
                        tool.downloadModel { pct ->
                            mainHandler.post { progressSink?.success(pct) }
                        }
                    }
                    "downloadWordData" -> runJob {
                        tool.downloadWordData { pct ->
                            mainHandler.post { progressSink?.success(pct) }
                        }
                    }
                    "deleteModel" -> runJob { tool.deleteModel() }
                    "checkPackageStatus" -> {
                        val files = filesDir.listFiles()?.map { it.name.lowercase() } ?: emptyList()
                        val hasModel = files.any { it.endsWith(".tflite") || it.endsWith(".onnx") || it.endsWith(".bin") || it.contains("model") }
                        val hasWords = files.any { it.contains("word") || it.contains("vocab") || it.contains("label") || it.endsWith(".json") || it.endsWith(".txt") }
                        result.success(mapOf("model" to hasModel, "words" to hasWords))
                    }
                    "prewarm" -> runJob { tool.prewarm() }
                    "selfTest" -> runJob { tool.selfTest() }
                    "describeImage" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("INVALID_ARGS", "Missing 'path'", null)
                        } else {
                            val screenW = (call.argument<Double>("screenW") ?: 0.0).toFloat()
                            val screenH = (call.argument<Double>("screenH") ?: 0.0).toFloat()
                            val winLeft = (call.argument<Double>("winLeft") ?: 0.0).toFloat()
                            val winTop = (call.argument<Double>("winTop") ?: 0.0).toFloat()
                            val winWidth = (call.argument<Double>("winWidth") ?: 0.0).toFloat()
                            val winHeight = (call.argument<Double>("winHeight") ?: 0.0).toFloat()
                            val mirror = call.argument<Boolean>("mirror") ?: false
                            runJob {
                                tool.describeImage(
                                    Uri.fromFile(File(path)),
                                    screenW,
                                    screenH,
                                    winLeft,
                                    winTop,
                                    winWidth,
                                    winHeight,
                                    mirror,
                                )
                            }
                        }
                    }
                    "compressImage" -> {
                        val path = call.argument<String>("path")
                        val quality = call.argument<Int>("quality") ?: 76
                        val maxDim = call.argument<Int>("maxDim") ?: 512
                        val maxBytes = call.argument<Int>("maxBytes") ?: (60 * 1024)
                        if (path == null) {
                            result.error("INVALID_ARGS", "Missing 'path'", null)
                        } else {
                            worker.execute {
                                try {
                                    val outPath = compressor.compressImage(path, quality, maxDim, maxBytes)
                                    mainHandler.post { result.success(outPath) }
                                } catch (e: Exception) {
                                    mainHandler.post { result.error("COMPRESS_ERROR", e.message, null) }
                                }
                            }
                        }
                    }
                    "enhanceImage" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("INVALID_ARGS", "Missing 'path'", null)
                        } else {
                            worker.execute {
                                try {
                                    val outPath = compressor.enhanceImage(path)
                                    mainHandler.post { result.success(outPath) }
                                } catch (e: Exception) {
                                    mainHandler.post { result.error("ENHANCE_ERROR", e.message, null) }
                                }
                            }
                        }
                    }
                    "embedText" -> {
                        val query = call.argument<String>("query")
                        if (query.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Missing 'query'", null)
                        } else {
                            worker.execute {
                                try {
                                    val vec = tool.embedText(query)
                                    mainHandler.post { result.success(vec) }
                                } catch (e: Exception) {
                                    mainHandler.post { result.error("EMBEDDING_ERROR", e.message, null) }
                                }
                            }
                        }
                    }
                    "analyzeStamp" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("INVALID_ARGS", "Missing 'path'", null)
                        } else {
                            val screenW = (call.argument<Double>("screenW") ?: 0.0).toFloat()
                            val screenH = (call.argument<Double>("screenH") ?: 0.0).toFloat()
                            val winLeft = (call.argument<Double>("winLeft") ?: 0.0).toFloat()
                            val winTop = (call.argument<Double>("winTop") ?: 0.0).toFloat()
                            val winWidth = (call.argument<Double>("winWidth") ?: 0.0).toFloat()
                            val winHeight = (call.argument<Double>("winHeight") ?: 0.0).toFloat()
                            val mirror = call.argument<Boolean>("mirror") ?: false
                            worker.execute {
                                try {
                                    val json = tool.analyzeStamp(
                                        Uri.fromFile(File(path)),
                                        screenW,
                                        screenH,
                                        winLeft,
                                        winTop,
                                        winWidth,
                                        winHeight,
                                        mirror,
                                    )
                                    mainHandler.post { result.success(json) }
                                } catch (e: Exception) {
                                    mainHandler.post { result.error("EMBEDDING_ERROR", e.message, null) }
                                }
                            }
                        }
                    }
                    "compare" -> {
                        val first = call.argument<String>("first")
                        val second = call.argument<String>("second")
                        if (first == null || second == null) {
                            result.error("INVALID_ARGS", "Missing 'first' or 'second'", null)
                        } else {
                            runJob { tool.compare(Uri.fromFile(File(first)), Uri.fromFile(File(second))) }
                        }
                    }
                    "analyseText" -> {
                        val text = call.argument<String>("text") ?: ""
                        runJob { tool.analyseText(text) }
                    }
                    "search" -> {
                        val query = call.argument<String>("query") ?: ""
                        runJob { tool.search(query) }
                    }
                    "soundShutter" -> { synth.playShutter(); result.success(null) }
                    "soundZip" -> { synth.playZip(); result.success(null) }
                    "soundTick" -> {
                        val pitch = call.argument<Double>("pitch") ?: 1400.0
                        synth.playTick(pitch)
                        result.success(null)
                    }
                    "soundRip" -> { synth.playRip(); result.success(null) }
                    "soundThud" -> {
                        val v = call.argument<Double>("velocity") ?: 300.0
                        synth.playThud(v)
                        result.success(null)
                    }
                    "soundDing" -> { synth.playDing(); result.success(null) }
                    "vibrate" -> {
                        val list = call.argument<List<Int>>("pattern") ?: emptyList()
                        synth.vibrate(list.map { it.toLong() }.toLongArray())
                        result.success(null)
                    }
                    "getLocationInfo" -> {
                        worker.execute {
                            try {
                                val lm = getSystemService(android.content.Context.LOCATION_SERVICE) as android.location.LocationManager
                                @Suppress("MissingPermission")
                                val loc = lm.getLastKnownLocation(android.location.LocationManager.GPS_PROVIDER)
                                    ?: lm.getLastKnownLocation(android.location.LocationManager.NETWORK_PROVIDER)
                                if (loc == null) {
                                    mainHandler.post { result.success(null) }
                                } else {
                                    var city = ""
                                    var state = ""
                                    var country = ""
                                    try {
                                        val geocoder = android.location.Geocoder(this, java.util.Locale.getDefault())
                                        @Suppress("DEPRECATION")
                                        val list = geocoder.getFromLocation(loc.latitude, loc.longitude, 1)
                                        if (!list.isNullOrEmpty()) {
                                            city = list[0].locality ?: list[0].subAdminArea ?: ""
                                            state = list[0].adminArea ?: ""
                                            country = list[0].countryName ?: ""
                                        }
                                    } catch (_: Exception) {}
                                    val map = mapOf(
                                        "lat" to loc.latitude,
                                        "lng" to loc.longitude,
                                        "city" to city,
                                        "state" to state,
                                        "country" to country,
                                    )
                                    mainHandler.post { result.success(map) }
                                }
                            } catch (_: Exception) {
                                mainHandler.post { result.success(null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::synth.isInitialized) synth.close()
        worker.execute {
            if (::tool.isInitialized) tool.close()
            worker.shutdown()
        }
    }
}
