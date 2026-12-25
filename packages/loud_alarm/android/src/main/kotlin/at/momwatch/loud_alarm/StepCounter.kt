package at.momwatch.loud_alarm

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

/**
 * Schrittzähler des Handys (TYPE_STEP_COUNTER, derselbe wie bei Samsung Health oder Google Fit).
 * Der Sensor zählt die Schritte seit dem letzten Neustart; Mom Watch rechnet daraus selbst
 * Tages- und Tour-Schritte. Ab Android 10 braucht es die Berechtigung „Körperliche Aktivität“.
 */
object StepCounter {
    private var keeper: SensorEventListener? = null

    private fun sm(ctx: Context) = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private fun sensor(ctx: Context): Sensor? = sm(ctx).getDefaultSensor(Sensor.TYPE_STEP_COUNTER)

    fun granted(ctx: Context): Boolean = Build.VERSION.SDK_INT < 29 ||
        ctx.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    fun status(ctx: Context): Map<String, Any?> = mapOf("available" to (sensor(ctx) != null), "granted" to granted(ctx))

    /** Einmal lesen: Zählerstand oder null (kein Sensor, keine Berechtigung, nach 4 s keine Antwort). */
    fun read(ctx: Context, result: MethodChannel.Result) {
        val s = sensor(ctx)
        if (s == null || !granted(ctx)) {
            result.success(status(ctx) + ("steps" to null))
            return
        }
        val manager = sm(ctx)
        val handler = Handler(Looper.getMainLooper())
        var done = false
        val listener = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                if (done) return
                done = true
                manager.unregisterListener(this)
                handler.removeCallbacksAndMessages(null)
                result.success(mapOf("available" to true, "granted" to true, "steps" to e.values[0].toLong()))
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        manager.registerListener(listener, s, SensorManager.SENSOR_DELAY_NORMAL, 0, handler)
        handler.postDelayed({
            if (!done) {
                done = true
                manager.unregisterListener(listener)
                result.success(mapOf("available" to true, "granted" to true, "steps" to null))
            }
        }, 4000)
    }

    /**
     * Während einer eigenen Tour den Sensor angemeldet halten. Die meisten Handys zählen ohnehin immer,
     * manche aber nur, solange eine App den Zähler angemeldet hat. Gebündelt (alle paar Minuten),
     * kostet praktisch keinen Akku.
     */
    fun keep(ctx: Context, on: Boolean): Boolean {
        if (on && keeper != null) return true // schon angemeldet, nicht jedes Mal neu
        val manager = sm(ctx)
        keeper?.let { manager.unregisterListener(it) }
        keeper = null
        val s = sensor(ctx) ?: return false
        if (!on || !granted(ctx)) return false
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {}
            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        keeper = l
        return manager.registerListener(l, s, SensorManager.SENSOR_DELAY_NORMAL, 5 * 60 * 1000 * 1000)
    }
}
