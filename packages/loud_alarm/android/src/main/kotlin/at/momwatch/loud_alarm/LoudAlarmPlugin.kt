package at.momwatch.loud_alarm

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.Manifest
import android.app.Activity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Lauter Alarm trotz Lautlos: prüft alles, was dafür nötig ist, öffnet die passenden
 * Android-Einstellungen und stellt die Wecker-Lautstärke hoch.
 * Läuft auch im Hintergrund-Empfang von Firebase (wird dort automatisch registriert).
 */
class LoudAlarmPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {
    private lateinit var channel: MethodChannel
    private lateinit var ctx: Context
    private lateinit var motionChannel: EventChannel
    private lateinit var motion: MotionStream
    private var activity: Activity? = null
    private var binding: ActivityPluginBinding? = null
    private var pendingSteps: MethodChannel.Result? = null

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        activity = b.activity
        binding = b
        b.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        binding?.removeRequestPermissionsResultListener(this)
        binding = null
        activity = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) = onAttachedToActivity(b)

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        if (requestCode != STEPS_REQUEST) return false
        pendingSteps?.success(StepCounter.granted(ctx))
        pendingSteps = null
        return true
    }

    /** Berechtigung „Körperliche Aktivität“ (Schrittzähler) erfragen. Liefert true, wenn sie da ist. */
    private fun requestSteps(result: MethodChannel.Result) {
        val a = activity
        if (StepCounter.granted(ctx) || Build.VERSION.SDK_INT < 29 || a == null || pendingSteps != null) {
            result.success(StepCounter.granted(ctx))
            return
        }
        pendingSteps = result
        a.requestPermissions(arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), STEPS_REQUEST)
    }

    companion object {
        private const val STEPS_REQUEST = 4711
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        ctx = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "mom_watch/loud_alarm")
        channel.setMethodCallHandler(this)
        motion = MotionStream(ctx)
        motionChannel = EventChannel(binding.binaryMessenger, "mom_watch/motion")
        motionChannel.setStreamHandler(motion)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        motionChannel.setStreamHandler(null)
        motion.stop()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "status" -> result.success(status(call.argument<String>("channel")))
                "ensureAlarmVolume" -> result.success(ensureAlarmVolume(call.argument<Double>("min") ?: 0.8))
                "open" -> result.success(open(call.argument<String>("what") ?: "app", call.argument<String>("channel")))
                "playSound" -> result.success(AlarmSound.start(ctx, call.argument<Int>("id") ?: 0,
                    call.argument<Boolean>("loop") ?: true, call.argument<Int>("max") ?: 300,
                    call.argument<Boolean>("ping") ?: false, call.argument<String>("title")))
                "stopSound" -> { AlarmSound.stop(ctx, call.argument<List<Int>>("ids") ?: emptyList()); result.success(null) }
                "scheduleSound" -> result.success(AlarmSound.schedule(ctx, call.argument<Int>("id") ?: 0,
                    (call.argument<Number>("at") ?: 0).toLong()))
                "cancelSound" -> { AlarmSound.cancel(ctx, call.argument<Int>("id") ?: 0); result.success(null) }
                "stepsStatus" -> result.success(StepCounter.status(ctx))
                "stepsRead" -> StepCounter.read(ctx, result)
                "stepsRequest" -> requestSteps(result)
                "stepsKeep" -> result.success(StepCounter.keep(ctx, call.argument<Boolean>("on") ?: false))
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("loud_alarm", e.message, null)
        }
    }

    private fun status(channelId: String?): Map<String, Any?> {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
        val ch = if (channelId != null && Build.VERSION.SDK_INT >= 26) nm.getNotificationChannel(channelId) else null
        return mapOf(
            "sdk" to Build.VERSION.SDK_INT,
            "maker" to Build.MANUFACTURER,
            "notifications" to nm.areNotificationsEnabled(),
            "fullScreen" to (if (Build.VERSION.SDK_INT >= 34) nm.canUseFullScreenIntent() else true),
            "dndAccess" to nm.isNotificationPolicyAccessGranted,
            "dndOn" to (nm.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL),
            "battery" to pm.isIgnoringBatteryOptimizations(ctx.packageName),
            "ringer" to am.ringerMode, // 0 lautlos, 1 vibrieren, 2 normal
            "alarmVolume" to am.getStreamVolume(AudioManager.STREAM_ALARM),
            "alarmMax" to am.getStreamMaxVolume(AudioManager.STREAM_ALARM),
            "channelExists" to (ch != null),
            "channelImportance" to (if (Build.VERSION.SDK_INT >= 26) ch?.importance else null),
            "channelBypassDnd" to (if (Build.VERSION.SDK_INT >= 26) ch?.canBypassDnd() else null),
            "channelSound" to (if (Build.VERSION.SDK_INT >= 26) ch?.sound != null else null),
        )
    }

    /** Wecker-Lautstärke auf mindestens [min] (0…1) des Maximums. Liefert die neue Stufe 0…1. */
    private fun ensureAlarmVolume(min: Double): Double {
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val max = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
        val want = Math.ceil(max * min.coerceIn(0.0, 1.0)).toInt().coerceIn(1, max)
        if (am.getStreamVolume(AudioManager.STREAM_ALARM) < want) {
            try {
                am.setStreamVolume(AudioManager.STREAM_ALARM, want, 0)
            } catch (_: SecurityException) {
                // z. B. während „Nicht stören“ ohne Freigabe: dann bleibt es, wie es ist
            }
        }
        return am.getStreamVolume(AudioManager.STREAM_ALARM).toDouble() / max
    }

    private fun open(what: String, channelId: String?): Boolean {
        val pkg = ctx.packageName
        val candidates = mutableListOf<Intent>()
        when (what) {
            "dnd" -> candidates += Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
            "fullScreen" -> if (Build.VERSION.SDK_INT >= 34)
                candidates += Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$pkg"))
            "battery" -> {
                candidates += Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$pkg"))
                candidates += Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            }
            "channel" -> if (Build.VERSION.SDK_INT >= 26 && channelId != null)
                candidates += Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, pkg).putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
            "notifications" -> if (Build.VERSION.SDK_INT >= 26)
                candidates += Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, pkg)
            "sound" -> candidates += Intent(Settings.ACTION_SOUND_SETTINGS)
        }
        candidates += Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$pkg"))
        for (i in candidates) {
            try {
                ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
                // nächste Möglichkeit
            }
        }
        return false
    }
}
