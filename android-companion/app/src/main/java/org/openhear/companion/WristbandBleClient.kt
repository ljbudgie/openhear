package org.openhear.companion

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.util.Log
import org.openhear.companion.core.ReconnectPolicy
import org.openhear.companion.core.WristbandPacket
import java.util.UUID

/**
 * Bluetooth Low Energy client for the OpenHear-v2 wristband.
 *
 * Scans for the advertised name "OpenHear-v2" or the Nordic UART service,
 * connects, finds 6E400002-B5A3-F393-E0A9-E50E24DCCA9E and writes the
 * canonical 3-byte packet there. While the user wants a connection, a lost
 * link leads to a new scan after the delay given by [ReconnectPolicy].
 *
 * Callers must hold BLUETOOTH_SCAN and BLUETOOTH_CONNECT (Android 12+) or
 * location permission (Android 11 and earlier) before calling connect().
 * Packets are never queued: one sent while disconnected is dropped, so a
 * stale alert is not delivered late.
 *
 * Not tested on a phone or against a wristband.
 */
@SuppressLint("MissingPermission")
class WristbandBleClient(
    private val context: Context,
    private val onStatus: (Status) -> Unit,
) {
    enum class Status(val text: String) {
        IDLE("Wristband: not connected"),
        SCANNING("Wristband: looking for OpenHear-v2"),
        CONNECTING("Wristband: connecting"),
        CONNECTED("Wristband: connected"),
        WAITING_TO_RETRY("Wristband: disconnected, will try again"),
        BLUETOOTH_OFF("Wristband: Bluetooth is switched off"),
    }

    private val handler = Handler(Looper.getMainLooper())
    private val policy = ReconnectPolicy()
    private val adapter: BluetoothAdapter? =
        (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    private var gatt: BluetoothGatt? = null
    private var rxCharacteristic: BluetoothGattCharacteristic? = null
    private var scanning = false
    private var status = Status.IDLE

    val isConnected: Boolean get() = status == Status.CONNECTED && rxCharacteristic != null

    fun connect() {
        policy.userConnect()
        startScan()
    }

    fun disconnect() {
        policy.userDisconnect()
        handler.removeCallbacksAndMessages(null)
        stopScan()
        closeGatt()
        setStatus(Status.IDLE)
    }

    /** Writes a 3-byte packet. Returns true if the write was handed to Android. */
    fun send(packet: ByteArray): Boolean {
        val g = gatt ?: return false
        val ch = rxCharacteristic ?: return false
        if (packet.size != WristbandPacket.LENGTH) return false
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                g.writeCharacteristic(ch, packet, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT) ==
                    BluetoothStatusCodes.SUCCESS
            } else {
                @Suppress("DEPRECATION")
                run {
                    ch.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                    ch.value = packet
                    @Suppress("DEPRECATION")
                    g.writeCharacteristic(ch)
                }
            }
        } catch (e: SecurityException) {
            Log.w(TAG, "Bluetooth permission missing", e)
            false
        }
    }

    // MARK: scanning

    private fun startScan() {
        if (!policy.wanted || scanning || gatt != null) return
        val scanner = adapter?.bluetoothLeScanner
        if (adapter?.isEnabled != true || scanner == null) {
            setStatus(Status.BLUETOOTH_OFF)
            scheduleRetry()
            return
        }
        setStatus(Status.SCANNING)
        // Two filters are ORed: by name, or by the Nordic UART service.
        val filters = listOf(
            ScanFilter.Builder().setDeviceName(WristbandPacket.DEVICE_NAME).build(),
            ScanFilter.Builder().setServiceUuid(ParcelUuid(UART_SERVICE)).build(),
        )
        val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
        try {
            scanner.startScan(filters, settings, scanCallback)
            scanning = true
        } catch (e: SecurityException) {
            Log.w(TAG, "Bluetooth scan permission missing", e)
            return
        }
        handler.postDelayed({
            if (scanning) {
                stopScan()
                scheduleRetry()
            }
        }, SCAN_TIMEOUT_MS)
    }

    private fun stopScan() {
        if (!scanning) return
        scanning = false
        try {
            adapter?.bluetoothLeScanner?.stopScan(scanCallback)
        } catch (e: SecurityException) {
            Log.w(TAG, "Bluetooth scan permission missing", e)
        }
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            handler.post {
                if (!scanning || gatt != null) return@post
                stopScan()
                connectTo(result.device)
            }
        }

        override fun onScanFailed(errorCode: Int) {
            handler.post {
                scanning = false
                scheduleRetry()
            }
        }
    }

    private fun connectTo(device: BluetoothDevice) {
        setStatus(Status.CONNECTING)
        gatt = try {
            device.connectGatt(context, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
        } catch (e: SecurityException) {
            null
        }
        if (gatt == null) scheduleRetry()
    }

    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, statusCode: Int, newState: Int) {
            handler.post {
                if (g !== gatt) {
                    g.close()
                    return@post
                }
                when (newState) {
                    BluetoothProfile.STATE_CONNECTED -> if (statusCode == BluetoothGatt.GATT_SUCCESS) {
                        g.discoverServices()
                    } else {
                        lostLink()
                    }
                    BluetoothProfile.STATE_DISCONNECTED -> lostLink()
                }
            }
        }

        override fun onServicesDiscovered(g: BluetoothGatt, statusCode: Int) {
            handler.post {
                if (g !== gatt) return@post
                val service = g.getService(UART_SERVICE)
                val rx = service?.getCharacteristic(UART_RX)
                if (rx == null) {
                    lostLink()
                    return@post
                }
                rxCharacteristic = rx
                policy.connected()
                setStatus(Status.CONNECTED)
            }
        }
    }

    private fun lostLink() {
        closeGatt()
        scheduleRetry()
    }

    private fun closeGatt() {
        rxCharacteristic = null
        gatt?.let {
            try {
                it.disconnect()
                it.close()
            } catch (e: SecurityException) {
                Log.w(TAG, "Bluetooth permission missing", e)
            }
        }
        gatt = null
    }

    private fun scheduleRetry() {
        when (val action = policy.linkLost()) {
            is ReconnectPolicy.Action.StayIdle -> setStatus(Status.IDLE)
            is ReconnectPolicy.Action.RetryAfter -> {
                if (status != Status.BLUETOOTH_OFF) setStatus(Status.WAITING_TO_RETRY)
                handler.removeCallbacksAndMessages(null)
                handler.postDelayed({ startScan() }, action.delayMs)
            }
        }
    }

    private fun setStatus(s: Status) {
        status = s
        onStatus(s)
    }

    companion object {
        private const val TAG = "OpenHearBle"
        private const val SCAN_TIMEOUT_MS = 15_000L
        val UART_SERVICE: UUID = UUID.fromString(WristbandPacket.UART_SERVICE_UUID)
        val UART_RX: UUID = UUID.fromString(WristbandPacket.UART_RX_UUID)
    }
}
