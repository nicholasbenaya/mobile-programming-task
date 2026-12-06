package id.rondadigital.ronda_app

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val SOS_ALARM_CHANNEL = "id.rondadigital.ronda_app/sos_alarm"
        private const val DEFAULT_DURATION_MS = 9000L
        private const val MIN_DURATION_MS = 3000L
        private const val MAX_DURATION_MS = 15000L
        private val VIBRATION_WAVEFORM = longArrayOf(0L, 500L, 250L, 500L, 250L, 500L)
    }

    private var mediaPlayer: MediaPlayer? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val autoStopRunnable = Runnable { stopSosSiren() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SOS_ALARM_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "playSosAlarm" -> {
                    val rawDuration = when (val arg = call.arguments) {
                        is Number -> arg.toLong()
                        is Map<*, *> -> (arg["durationMs"] as? Number)?.toLong()
                        else -> null
                    }
                    val durationMs = (rawDuration ?: DEFAULT_DURATION_MS)
                        .coerceIn(MIN_DURATION_MS, MAX_DURATION_MS)
                    playSosSiren(durationMs)
                    result.success(true)
                }
                "stopSosAlarm" -> {
                    stopSosSiren()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        stopSosSiren()
        super.onDestroy()
    }

    private fun playSosSiren(durationMs: Long) {
        stopSosSiren()

        // Apply USAGE_ALARM before setDataSource/prepare so Android routes audio to the alarm stream.
        val alarmAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val player = MediaPlayer()
        try {
            player.setAudioAttributes(alarmAttributes)
            val afd = resources.openRawResourceFd(R.raw.sos_alarm)
            if (afd != null) {
                try {
                    player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                } finally {
                    try {
                        afd.close()
                    } catch (_: Throwable) {
                    }
                }
                player.isLooping = true
                player.prepare()
                player.start()
                mediaPlayer = player
            } else {
                player.release()
            }
        } catch (_: Throwable) {
            try {
                player.release()
            } catch (_: Throwable) {
            }
        }

        try {
            val vibrator = resolveVibrator()
            if (vibrator?.hasVibrator() == true) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val effect = VibrationEffect.createWaveform(VIBRATION_WAVEFORM, 0)
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(effect, alarmAttributes)
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(VIBRATION_WAVEFORM, 0)
                }
            }
        } catch (_: Throwable) {
        }

        mainHandler.removeCallbacks(autoStopRunnable)
        mainHandler.postDelayed(autoStopRunnable, durationMs)
    }

    private fun stopSosSiren() {
        mainHandler.removeCallbacks(autoStopRunnable)

        val activePlayer = mediaPlayer
        mediaPlayer = null
        if (activePlayer != null) {
            try {
                if (activePlayer.isPlaying) {
                    activePlayer.stop()
                }
            } catch (_: Throwable) {
            }
            try {
                activePlayer.release()
            } catch (_: Throwable) {
            }
        }

        try {
            resolveVibrator()?.cancel()
        } catch (_: Throwable) {
        }
    }

    private fun resolveVibrator(): Vibrator? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                manager?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
        } catch (_: Throwable) {
            null
        }
    }
}
