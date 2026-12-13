package at.momwatch.loud_alarm

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings

/**
 * Spielt den Alarm-Ton selbst ab, wie eine Wecker-App: MediaPlayer auf dem Wecker-Stream (USAGE_ALARM).
 * Grund: Manche Handys (z. B. Samsung) spielen den Ton einer Benachrichtigung bei „Lautlos“ nicht ab,
 * auch wenn ihr Kanal den Wecker-Ton nutzt – sie vibrieren nur. Einen Wecker-Ton aus einem eigenen
 * Dienst spielen sie dagegen immer, solange die Wecker-Lautstärke nicht 0 ist.
 */
object AlarmSound {
    const val EXTRA_ID = "id"
    const val EXTRA_LOOP = "loop"
    const val EXTRA_MAX = "max"
    const val EXTRA_PING = "ping"
    const val EXTRA_TITLE = "title"
    const val ACTION_STOP = "at.momwatch.loud_alarm.STOP"
    private const val PREFS = "loud_alarm"
    private const val SCHED = "sched"

    /** Ton starten. false = Android lässt den Dienst gerade nicht starten (dann bleibt der Ton der Meldung). */
    fun start(ctx: Context, id: Int, loop: Boolean, maxSeconds: Int, ping: Boolean, title: String?): Boolean {
        val i = Intent(ctx, AlarmSoundService::class.java)
            .putExtra(EXTRA_ID, id).putExtra(EXTRA_LOOP, loop).putExtra(EXTRA_MAX, maxSeconds)
            .putExtra(EXTRA_PING, ping).putExtra(EXTRA_TITLE, title)
        return try {
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(i) else ctx.startService(i)
            true
        } catch (_: Exception) {
            false
        }
    }

    /** Ton aus: nur wenn er zu einer der [ids] gehört (leer = immer). */
    fun stop(ctx: Context, ids: List<Int>) {
        val cur = AlarmSoundService.currentId ?: return
        if (ids.isNotEmpty() && cur !in ids) return
        try {
            ctx.startService(Intent(ctx, AlarmSoundService::class.java).setAction(ACTION_STOP))
        } catch (_: Exception) {
            AlarmSoundService.instance?.stopSelf()
        }
    }

    private fun pending(ctx: Context, id: Int): PendingIntent = PendingIntent.getBroadcast(
        ctx, id, Intent(ctx, AlarmFireReceiver::class.java).putExtra(EXTRA_ID, id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Ton zu einer festen Zeit (auch bei geschlossener App und nach Neustart). */
    fun schedule(ctx: Context, id: Int, atMs: Long, remember: Boolean = true): Boolean {
        if (atMs <= System.currentTimeMillis()) return false
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = pending(ctx, id)
        var ok = false
        try {
            val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
            val show = launch?.let { PendingIntent.getActivity(ctx, id, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE) }
            am.setAlarmClock(AlarmManager.AlarmClockInfo(atMs, show), pi)
            ok = true
        } catch (_: Exception) {
            try {
                if (Build.VERSION.SDK_INT >= 23) am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi)
                else am.setExact(AlarmManager.RTC_WAKEUP, atMs, pi)
                ok = true
            } catch (_: Exception) {
                ok = false
            }
        }
        if (ok && remember) {
            val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val set = (p.getStringSet(SCHED, emptySet()) ?: emptySet()).filterNot { it.startsWith("$id:") }.toMutableSet()
            set.add("$id:$atMs")
            p.edit().putStringSet(SCHED, set).apply()
        }
        return ok
    }

    fun cancel(ctx: Context, id: Int) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        try {
            am.cancel(pending(ctx, id))
        } catch (_: Exception) {}
        forget(ctx, id)
    }

    fun forget(ctx: Context, id: Int) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val set = (p.getStringSet(SCHED, emptySet()) ?: emptySet()).filterNot { it.startsWith("$id:") }.toSet()
        p.edit().putStringSet(SCHED, set).apply()
    }

    /** Nach Neustart oder Update: gemerkte künftige Töne wieder stellen. */
    fun reschedule(ctx: Context) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val keep = mutableSetOf<String>()
        for (e in p.getStringSet(SCHED, emptySet()) ?: emptySet()) {
            val parts = e.split(":")
            val id = parts.getOrNull(0)?.toIntOrNull() ?: continue
            val at = parts.getOrNull(1)?.toLongOrNull() ?: continue
            if (at > now && schedule(ctx, id, at, remember = false)) keep.add(e)
        }
        p.edit().putStringSet(SCHED, keep).apply()
    }

    fun ensureVolume(ctx: Context, min: Double) {
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val max = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
        val want = Math.ceil(max * min.coerceIn(0.0, 1.0)).toInt().coerceIn(1, max)
        if (am.getStreamVolume(AudioManager.STREAM_ALARM) < want) {
            try {
                am.setStreamVolume(AudioManager.STREAM_ALARM, want, 0)
            } catch (_: SecurityException) {}
        }
    }
}

class AlarmFireReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val id = intent.getIntExtra(AlarmSound.EXTRA_ID, 0)
        AlarmSound.forget(ctx, id)
        AlarmSound.start(ctx, id, loop = true, maxSeconds = 300, ping = false, title = null)
    }
}

class AlarmBootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        AlarmSound.reschedule(ctx)
    }
}

class AlarmSoundService : Service() {
    companion object {
        @Volatile var currentId: Int? = null
        @Volatile var instance: AlarmSoundService? = null
        private const val NOTIFICATION_ID = 0x4D57A1
        private const val CHANNEL = "alarm_sound_v1"
    }

    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())
    private val stopper = Runnable { stopSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == AlarmSound.ACTION_STOP) {
            // Auch beim Stoppen kurz in den Vordergrund, sonst beendet Android die App (startForegroundService-Regel)
            goForeground(null)
            stopSelf()
            return START_NOT_STICKY
        }
        val id = intent?.getIntExtra(AlarmSound.EXTRA_ID, 0) ?: 0
        val loop = intent?.getBooleanExtra(AlarmSound.EXTRA_LOOP, true) ?: true
        val max = intent?.getIntExtra(AlarmSound.EXTRA_MAX, 300) ?: 300
        val ping = intent?.getBooleanExtra(AlarmSound.EXTRA_PING, false) ?: false
        goForeground(intent?.getStringExtra(AlarmSound.EXTRA_TITLE))
        // Ein laufender Alarm wird von einem kurzen Erinnerungs-Ton nicht unterbrochen
        if (ping && player?.isPlaying == true && currentId != null) return START_NOT_STICKY
        currentId = id
        play(loop, ping)
        handler.removeCallbacks(stopper)
        handler.postDelayed(stopper, max.coerceIn(3, 900) * 1000L)
        return START_NOT_STICKY
    }

    private fun goForeground(title: String?) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
            val ch = NotificationChannel(CHANNEL, "Alarm-Ton", NotificationManager.IMPORTANCE_LOW)
            ch.setSound(null, null)
            ch.enableVibration(false)
            ch.setShowBadge(false)
            nm.createNotificationChannel(ch)
        }
        val stop = PendingIntent.getService(
            this, 1, Intent(this, AlarmSoundService::class.java).setAction(AlarmSound.ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val open = launch?.let { PendingIntent.getActivity(this, 2, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE) }
        val icon = applicationInfo.icon.takeIf { it != 0 } ?: android.R.drawable.ic_lock_idle_alarm
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        val n = b.setSmallIcon(icon)
            .setContentTitle(title ?: "Mom Watch")
            .setContentText("🔔 Alarm-Ton läuft")
            .setOngoing(true)
            .setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "Ton aus", stop).build())
            .build()
        try {
            if (Build.VERSION.SDK_INT >= 29) startForeground(NOTIFICATION_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            else startForeground(NOTIFICATION_ID, n)
        } catch (_: Exception) {
            // Darf nicht in den Vordergrund (selten): Ton trotzdem versuchen, Android beendet ihn ggf.
        }
    }

    private fun play(loop: Boolean, ping: Boolean) {
        stopPlayer()
        AlarmSound.ensureVolume(this, if (ping) 0.6 else 0.85)
        val type = if (ping) RingtoneManager.TYPE_NOTIFICATION else RingtoneManager.TYPE_ALARM
        val candidates = listOfNotNull(
            RingtoneManager.getActualDefaultRingtoneUri(this, type),
            RingtoneManager.getDefaultUri(type),
            if (ping) Settings.System.DEFAULT_NOTIFICATION_URI else Settings.System.DEFAULT_ALARM_ALERT_URI,
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
        )
        for (uri in candidates) {
            if (tryPlay(uri, loop)) return
        }
        if (!loop) stopSelf()
    }

    private fun tryPlay(uri: Uri, loop: Boolean): Boolean = try {
        val mp = MediaPlayer()
        mp.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        )
        mp.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
        mp.setDataSource(this, uri)
        mp.isLooping = loop
        if (!loop) mp.setOnCompletionListener { stopSelf() }
        mp.prepare()
        mp.start()
        player = mp
        true
    } catch (_: Exception) {
        false
    }

    private fun stopPlayer() {
        try {
            player?.stop()
        } catch (_: Exception) {}
        player?.release()
        player = null
    }

    override fun onDestroy() {
        handler.removeCallbacks(stopper)
        stopPlayer()
        currentId = null
        instance = null
        super.onDestroy()
    }
}
