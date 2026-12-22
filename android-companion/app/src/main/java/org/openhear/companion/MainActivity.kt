package org.openhear.companion

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.launch
import org.openhear.companion.core.WristbandPacket

/**
 * One screen: start or stop listening, choose strength (0 to 180), reconnect
 * or disconnect the wristband, and see the last alert.
 *
 * Built in code rather than XML so the draft stays small. Plain Android views.
 */
class MainActivity : ComponentActivity() {
    private var intensity = WristbandPacket.DEFAULT_INTENSITY

    private lateinit var statusText: TextView
    private lateinit var wristbandText: TextView
    private lateinit var lastAlertText: TextView
    private lateinit var strengthText: TextView
    private lateinit var listenButton: Button

    private val permissionRequest =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { results ->
            if (results[Manifest.permission.RECORD_AUDIO] == false) {
                statusText.text = "Microphone permission was not given, so listening cannot start."
            } else {
                // Started from the visible app, as Android requires for microphone services.
                ListeningService.start(this, intensity)
            }
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(buildScreen())
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                ListeningService.state.collect { s ->
                    statusText.text = s.message
                    wristbandText.text = s.wristband
                    lastAlertText.text = "Last alert: " + s.lastAlert
                    listenButton.text = if (s.listening) "Stop listening" else "Start listening"
                }
            }
        }
    }

    private fun requiredPermissions(): Array<String> {
        val list = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            list += Manifest.permission.BLUETOOTH_SCAN
            list += Manifest.permission.BLUETOOTH_CONNECT
        } else {
            list += Manifest.permission.ACCESS_FINE_LOCATION
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            list += Manifest.permission.POST_NOTIFICATIONS
        }
        return list.toTypedArray()
    }

    private fun onListenPressed() {
        if (ListeningService.state.value.listening) {
            ListeningService.send(this, ListeningService.ACTION_STOP)
            return
        }
        val missing = requiredPermissions().filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            ListeningService.start(this, intensity)
        } else {
            permissionRequest.launch(missing.toTypedArray())
        }
    }

    private fun buildScreen(): ScrollView {
        val pad = (16 * resources.displayMetrics.density).toInt()
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }
        fun text(initial: String, size: Float = 16f) = TextView(this).apply {
            text = initial
            textSize = size
            setPadding(0, pad / 2, 0, pad / 2)
        }

        column.addView(text("OpenHear Companion", 24f))
        column.addView(
            text(
                "Environmental sound awareness only. Not a hearing aid, not a medical " +
                    "device and not a safety alarm. Sound is classified on this phone and " +
                    "is not stored or sent anywhere.",
                14f,
            ),
        )

        listenButton = Button(this).apply {
            text = "Start listening"
            setOnClickListener { onListenPressed() }
        }
        column.addView(listenButton)

        statusText = text("Not listening.")
        column.addView(statusText)

        strengthText = text("Strength: $intensity of " + WristbandPacket.MAX_INTENSITY)
        column.addView(strengthText)
        column.addView(
            SeekBar(this).apply {
                max = WristbandPacket.MAX_INTENSITY
                progress = intensity
                contentDescription = "Vibration strength"
                setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                    override fun onProgressChanged(bar: SeekBar?, value: Int, fromUser: Boolean) {
                        intensity = WristbandPacket.clampIntensity(value)
                        strengthText.text = "Strength: $intensity of " + WristbandPacket.MAX_INTENSITY
                        if (fromUser && ListeningService.state.value.listening) {
                            ListeningService.send(
                                this@MainActivity,
                                ListeningService.ACTION_SET_INTENSITY,
                                intensity,
                            )
                        }
                    }

                    override fun onStartTrackingTouch(bar: SeekBar?) {}
                    override fun onStopTrackingTouch(bar: SeekBar?) {}
                })
            },
        )

        wristbandText = text(WristbandBleClient.Status.IDLE.text)
        column.addView(wristbandText)
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        row.addView(Button(this).apply {
            text = "Connect wristband"
            setOnClickListener {
                if (ListeningService.state.value.listening) {
                    ListeningService.send(this@MainActivity, ListeningService.ACTION_CONNECT)
                } else {
                    wristbandText.text = "Start listening first; the wristband link runs with it."
                }
            }
        })
        row.addView(Button(this).apply {
            text = "Disconnect"
            setOnClickListener {
                if (ListeningService.state.value.listening) {
                    ListeningService.send(this@MainActivity, ListeningService.ACTION_DISCONNECT)
                }
            }
        })
        column.addView(row)

        lastAlertText = text("Last alert: No alerts yet.")
        column.addView(lastAlertText)
        column.addView(
            text(
                "Listening is switched on here, while the app is open. It keeps running " +
                    "with a notification afterwards. Android does not allow the microphone " +
                    "to be started from the background.",
                14f,
            ),
        )
        return ScrollView(this).apply { addView(column) }
    }
}
