package com.example.sefer

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Debug
import android.view.WindowManager
import java.io.File
import java.security.MessageDigest

/**
 * Defensive runtime integrity & anti-reverse-engineering inspector for Android.
 *
 * Detects common compromise signals without falsely crashing developer/debug builds:
 * - Root binaries / Magisk / test-keys
 * - Active debugger / TracerPid ptrace attachment
 * - Dynamic instrumentation frameworks (Frida, Xposed, LSPosed, Substrate)
 * - Repackaged / tampered APK signing certificate (when expected SHA-256 is set)
 * - Emulator environment signals
 * - Optional FLAG_SECURE screen-capture blocking for sensitive views
 */
object SecurityGuard {

    // Replace with your release keystore SHA-256 (lowercase hex, no colons) before publishing.
    // Leave blank during development so debug signing keys do not falsely trigger tamper alerts.
    private const val EXPECTED_RELEASE_CERT_SHA256 = ""

    private val rootPaths = arrayOf(
        "/system/bin/su",
        "/system/xbin/su",
        "/sbin/su",
        "/system/sd/xbin/su",
        "/system/bin/failsafe/su",
        "/data/local/xbin/su",
        "/data/local/bin/su",
        "/data/local/su",
        "/su/bin/su",
        "/system/app/Superuser.apk",
        "/sbin/.magisk",
        "/cache/.disable_magisk",
        "/dev/.magisk.unblock"
    )

    private val hookKeywords = arrayOf(
        "frida",
        "xposed",
        "lsposed",
        "edxposed",
        "substrate",
        "libgadget",
        "magisk"
    )

    private val fridaPortsHex = setOf("69A2", "69A3") // 27042, 27043

    fun inspect(context: Context): Map<String, Any> {
        val flags = mutableListOf<String>()
        var riskScore = 0

        val isDebuggable = (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (isDebuggable) {
            flags.add("debuggable_build")
            // Debug builds are expected during development; only weight heavily in release checks.
        }

        if (isRooted()) {
            flags.add("root_detected")
            riskScore += 40
        }

        if (isDebuggerAttached()) {
            flags.add("debugger_attached")
            riskScore += if (isDebuggable) 0 else 45
        }

        if (hasHookingFramework()) {
            flags.add("hooking_framework_detected")
            riskScore += 60
        }

        if (hasFridaPortOpen()) {
            flags.add("frida_port_detected")
            riskScore += 60
        }

        if (isEmulator()) {
            flags.add("emulator_detected")
            riskScore += if (isDebuggable) 0 else 15
        }

        val certSha = getSigningCertSha256(context)
        if (EXPECTED_RELEASE_CERT_SHA256.isNotEmpty() && !isDebuggable) {
            if (certSha == null || !certSha.equals(EXPECTED_RELEASE_CERT_SHA256, ignoreCase = true)) {
                flags.add("signature_mismatch")
                riskScore += 80
            }
        }

        val installer = getInstallerPackage(context)
        val clampedScore = riskScore.coerceIn(0, 100)
        val level = when {
            clampedScore >= 60 -> "critical"
            clampedScore >= 30 -> "warning"
            else -> "trusted"
        }

        return mapOf(
            "riskScore" to clampedScore,
            "level" to level,
            "flags" to flags,
            "isDebugBuild" to isDebuggable,
            "isCompromised" to (!isDebuggable && clampedScore >= 60),
            "packageName" to context.packageName,
            "certSha256" to (certSha ?: ""),
            "installer" to (installer ?: "")
        )
    }

    fun setSecureScreen(activity: android.app.Activity, enabled: Boolean) {
        if (enabled) {
            activity.window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            activity.window?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    private fun isRooted(): Boolean {
        val tags = Build.TAGS
        if (tags != null && tags.contains("test-keys")) return true
        for (path in rootPaths) {
            try {
                if (File(path).exists()) return true
            } catch (_: Exception) {}
        }
        return false
    }

    private fun isDebuggerAttached(): Boolean {
        if (Debug.isDebuggerConnected() || Debug.waitingForDebugger()) return true
        return try {
            val status = File("/proc/self/status").readText()
            val match = Regex("TracerPid:\\s*(\\d+)").find(status)
            val pid = match?.groupValues?.get(1)?.toIntOrNull() ?: 0
            pid > 0
        } catch (_: Exception) {
            false
        }
    }

    private fun hasHookingFramework(): Boolean {
        return try {
            val maps = File("/proc/self/maps").readText().lowercase()
            hookKeywords.any { maps.contains(it) }
        } catch (_: Exception) {
            false
        }
    }

    private fun hasFridaPortOpen(): Boolean {
        return try {
            for (path in arrayOf("/proc/net/tcp", "/proc/net/tcp6")) {
                val file = File(path)
                if (!file.canRead()) continue
                val content = file.readText().uppercase()
                for (portHex in fridaPortsHex) {
                    if (content.contains(":$portHex ")) return true
                }
            }
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun isEmulator(): Boolean {
        val fingerprint = Build.FINGERPRINT.lowercase()
        val model = Build.MODEL.lowercase()
        val manufacturer = Build.MANUFACTURER.lowercase()
        val brand = Build.BRAND.lowercase()
        val device = Build.DEVICE.lowercase()
        val product = Build.PRODUCT.lowercase()
        return fingerprint.startsWith("generic") ||
            fingerprint.contains("vbox") ||
            fingerprint.contains("test-keys") ||
            model.contains("google_sdk") ||
            model.contains("emulator") ||
            model.contains("android sdk built for x86") ||
            manufacturer.contains("genymotion") ||
            (brand.startsWith("generic") && device.startsWith("generic")) ||
            product.contains("sdk_gphone") ||
            product.contains("simulator")
    }

    @Suppress("DEPRECATION")
    private fun getSigningCertSha256(context: Context): String? {
        return try {
            val pm = context.packageManager
            val certBytes = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val info = pm.getPackageInfo(
                    context.packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES
                )
                info.signingInfo?.apkContentsSigners?.firstOrNull()?.toByteArray()
            } else {
                val info = pm.getPackageInfo(
                    context.packageName,
                    PackageManager.GET_SIGNATURES
                )
                info.signatures?.firstOrNull()?.toByteArray()
            } ?: return null

            val md = MessageDigest.getInstance("SHA-256")
            md.digest(certBytes).joinToString("") { "%02x".format(it) }
        } catch (_: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun getInstallerPackage(context: Context): String? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName
            } else {
                context.packageManager.getInstallerPackageName(context.packageName)
            }
        } catch (_: Exception) {
            null
        }
    }
}
