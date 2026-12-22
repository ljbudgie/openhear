package org.openhear.companion

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.openhear.companion.core.AlertPipeline
import org.openhear.companion.core.WristbandPacket

/**
 * Microphone foreground service: records 16 kHz mono audio, classifies each
 * 0.975 s window with YAMNet, applies the OpenHear gate, and sends alerts to
 * the wristband.
 *
 * Android does not allow a microphone foreground service to be started from
 * the background, so this is only started by the Start button while the app
 * is open. It keeps running, with a visible notification, when the app is
 * left, until Stop is pressed.
 *
 * Audio is classified on the phone and discarded. Nothing is stored or sent
 * anywhere except the 3-byte packets to the user's own wristband.
 */
class ListeningService : Service() {
    private var worker: Thread? = null
    @Volatile private var running = false
    private var recorder: AudioRecord? = null
    private var classifier: YamnetClassifier? = null
    private var ble: WristbandBleClient? = null
    private val pipeline = AlertPipeline()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_SET_INTENSITY -> {
                if (!running) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                pipeline.intensity = WristbandPacket.clampIntensity(
                    intent.getIntExtra(EXTRA_INTENSITY, WristbandPacket.DEFAULT_INTENSITY),
                )
                return START_NOT_STICKY
            }
            ACTION_CONNECT -> {
                if (!running) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                ble?.connect()
                return START_NOT_STICKY
            }
            ACTION_DISCONNECT -> {
                if (!running) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                ble?.disconnect()
                return START_NOT_STICKY
            }
        }
        if (running) return START_NOT_STICKY
        if (!startInForeground()) {
            stopSelf()
            return START_NOT_STICKY
        }
        pipeline.intensity = WristbandPacket.clampIntensity(
            intent?.getIntExtra(EXTRA_INTENSITY, WristbandPacket.DEFAULT_INTENSITY)
                ?: WristbandPacket.DEFAULT_INTENSITY,
        )
        startListening()
        // Not restarted by the system after it is killed: listening must be
        // switched on again by the person, from inside the app.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        stopListening()
        super.onDestroy()
    }

    private fun startInForeground(): Boolean {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            _state.value = _state.value.copy(message = "Microphone permission is needed.")
            return false
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    getString(R.string.notification_channel),
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }
        val notification = buildNotification()
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                var type = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                if (hasBluetoothPermission()) {
                    type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
                }
                startForeground(NOTIFICATION_ID, notification, type)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (e: Exception) {
            Log.w(TAG, "Could not start foreground service", e)
            _state.value = _state.value.copy(message = "Listening could not start: " + e.message)
            false
        }
    }

    private fun hasBluetoothPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED

    private fun buildNotification(): Notification {
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, ListeningService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle(getString(R.string.notification_title))
            .setContentText(getString(R.string.notification_text))
            .setContentIntent(open)
            .addAction(0, getString(R.string.action_stop), stop)
            .setOngoing(true)
            .build()
    }

    private fun startListening() {
        running = true
        pipeline.reset()
        ble = WristbandBleClient(this) { status ->
            _state.value = _state.value.copy(wristband = status.text)
        }.also { it.connect() }
        _state.value = _state.value.copy(listening = true, message = "Listening.")
        worker = Thread({ runLoop() }, "openhear-listening").also { it.start() }
    }

    private fun stopListening() {
        running = false
        worker?.join(2000)
        worker = null
        ble?.disconnect()
        ble = null
        _state.value = _state.value.copy(listening = false, message = "Not listening.")
    }

    private fun runLoop() {
        val minBuffer = AudioRecord.getMinBufferSize(
            YamnetClassifier.SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        val bufferBytes = maxOf(minBuffer, YamnetClassifier.WINDOW_SAMPLES * 2 * 2)
        val record = try {
            AudioRecord(
                MediaRecorder.AudioSource.MIC,
                YamnetClassifier.SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                bufferBytes,
            )
        } catch (e: SecurityException) {
            fail("Microphone permission is needed.")
            return
        }
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            fail("The microphone could not be opened.")
            return
        }
        recorder = record
        val model = try {
            YamnetClassifier(this)
        } catch (e: Exception) {
            Log.w(TAG, "YAMNet could not be loaded", e)
            record.release()
            fail("The sound classifier could not be loaded.")
            return
        }
        classifier = model

        val pcm = ShortArray(YamnetClassifier.WINDOW_SAMPLES)
        val floats = FloatArray(YamnetClassifier.WINDOW_SAMPLES)
        try {
            record.startRecording()
            while (running) {
                var filled = 0
                while (running && filled < pcm.size) {
                    val n = record.read(pcm, filled, pcm.size - filled)
                    if (n <= 0) break
                    filled += n
                }
                if (!running || filled < pcm.size) continue
                for (i in pcm.indices) floats[i] = pcm[i] / 32768f
                val scores = model.classifyWindow(floats)
                val outcome = pipeline.process(scores, SystemClock.elapsedRealtime())
                val packet = outcome.packet ?: continue
                val sent = ble?.send(packet) ?: false
                _state.value = _state.value.copy(
                    lastAlert = outcome.classification.soundClass.key +
                        " (" + (outcome.classification.confidence * 100).toInt() + "%), packet " +
                        WristbandPacket.hex(packet) + if (sent) ", sent" else ", wristband not connected",
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "Listening stopped", e)
        } finally {
            try {
                record.stop()
            } catch (e: IllegalStateException) {
                // Already stopped.
            }
            record.release()
            recorder = null
            model.close()
            classifier = null
        }
    }

    private fun fail(message: String) {
        _state.value = _state.value.copy(message = message)
        stopSelf()
    }

    data class State(
        val listening: Boolean = false,
        val wristband: String = WristbandBleClient.Status.IDLE.text,
        val lastAlert: String = "No alerts yet.",
        val message: String = "Not listening.",
    )

    companion object {
        private const val TAG = "OpenHearListening"
        private const val CHANNEL_ID = "openhear_listening"
        private const val NOTIFICATION_ID = 1

        const val ACTION_START = "org.openhear.companion.START"
        const val ACTION_STOP = "org.openhear.companion.STOP"
        const val ACTION_SET_INTENSITY = "org.openhear.companion.SET_INTENSITY"
        const val ACTION_CONNECT = "org.openhear.companion.CONNECT"
        const val ACTION_DISCONNECT = "org.openhear.companion.DISCONNECT"
        const val EXTRA_INTENSITY = "intensity"

        private val _state = MutableStateFlow(State())
        /** Observed by the screen. */
        val state: StateFlow<State> = _state

        /** Starts listening. Call only from the visible app, after permissions are granted. */
        fun start(context: Context, intensity: Int) {
            val intent = Intent(context, ListeningService::class.java)
                .setAction(ACTION_START)
                .putExtra(EXTRA_INTENSITY, WristbandPacket.clampIntensity(intensity))
            ContextCompat.startForegroundService(context, intent)
        }

        fun send(context: Context, action: String, intensity: Int? = null) {
            val intent = Intent(context, ListeningService::class.java).setAction(action)
            if (intensity != null) intent.putExtra(EXTRA_INTENSITY, intensity)
            context.startService(intent)
        }
    }
}
