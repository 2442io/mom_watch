package at.momwatch.loud_alarm

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import kotlin.math.sqrt

/**
 * Beschleunigung für die Sturzerkennung: 50 Messwerte pro Sekunde, aber nur ein Paket pro Sekunde
 * an die App. Kann der Sensor selbst puffern, schläft der Prozessor dazwischen. Die Auswertung
 * bleibt in Dart (FallLogic); jeder Messwert trägt seine echte Sensor-Zeit, es geht nichts verloren.
 */
class MotionStream(private val ctx: Context) : EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private var thread: HandlerThread? = null
    private var listener: SensorEventListener? = null

    override fun onListen(args: Any?, sink: EventChannel.EventSink) {
        stop()
        val manager = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensor = manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        if (sensor == null) {
            sink.error("no_sensor", "Kein Beschleunigungssensor", null)
            return
        }
        val l = object : SensorEventListener {
            private val times = LongArray(MAX) // Mikrosekunden
            private val values = FloatArray(MAX) // Betrag in m/s²
            private var n = 0

            override fun onSensorChanged(e: SensorEvent) {
                val (x, y, z) = e.values
                times[n] = e.timestamp / 1000
                values[n] = sqrt(x * x + y * y + z * z)
                n++
                if (n < MAX && times[n - 1] - times[0] < BATCH_US) return
                val packet = mapOf("t" to times.copyOf(n), "a" to values.copyOf(n))
                n = 0
                main.post { if (listener === this) sink.success(packet) }
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
        }
        val th = HandlerThread("momwatch-motion").also { it.start() }
        thread = th
        listener = l
        if (!manager.registerListener(l, sensor, SensorManager.SENSOR_DELAY_GAME, BATCH_US, Handler(th.looper))) {
            stop()
            sink.error("no_sensor", "Beschleunigungssensor nicht verfügbar", null)
        }
    }

    override fun onCancel(args: Any?) = stop()

    fun stop() {
        listener?.let { (ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager).unregisterListener(it) }
        listener = null
        thread?.quitSafely()
        thread = null
    }

    private companion object {
        const val BATCH_US = 1_000_000
        const val MAX = 512
    }
}
