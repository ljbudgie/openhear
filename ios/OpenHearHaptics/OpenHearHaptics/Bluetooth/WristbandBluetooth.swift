import CoreBluetooth
import Foundation

/// Bluetooth link to an OpenHear wristband (micro:bit, XIAO nRF52840 "OpenHear-v2")
/// or a Bangle.js.
///
/// Nothing Bluetooth happens until connect() is called: the central manager
/// is only created then, so the app does not even ask for Bluetooth
/// permission before LJ taps Connect. Phone vibrations never depend on this.
///
/// Automatic reconnect: once Connect has been tapped, the app remembers that
/// the person wants the wristband. If the link drops, or an attempt fails, it
/// tries again by itself until Disconnect is tapped. It first asks
/// CoreBluetooth to reconnect to the same wristband, which waits with no time
/// limit until the wristband is back in range. If that is not possible, it
/// scans again. Reconnecting while the app is in the background is limited by
/// iOS, because the app does not use the bluetooth-central background mode or
/// state restoration.
///
/// Not yet compiled with Xcode or tested against a wristband.
final class WristbandBluetooth: NSObject, ObservableObject {
    enum Status: Equatable {
        case off
        case waitingForBluetooth
        case scanning
        case connecting(String)
        case connected(String)
        /// The link dropped or an attempt failed, and the app is trying again.
        case reconnecting(String)
        case problem(String)

        var text: String {
            switch self {
            case .off: return "Not connected. Bluetooth is not in use."
            case .waitingForBluetooth: return "Waiting for Bluetooth."
            case .scanning: return "Looking for a wristband."
            case .connecting(let name): return "Connecting to \(name)."
            case .connected(let name): return "Connected to \(name)."
            case .reconnecting(let name): return "Lost \(name). Trying to reconnect."
            case .problem(let message): return message
            }
        }
    }

    /// Nordic UART service, used by the OpenHear micro:bit firmware and Bangle.js.
    static let uartService = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
    /// The usual UART write characteristic. Only a preference: the writable
    /// characteristic is picked by its properties, because a micro:bit and a
    /// Bangle.js do not agree on which one receives.
    static let preferredWriteCharacteristic = CBUUID(string: "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")
    static let namePrefixes = ["OpenHear", "Bangle"]
    static let scanTimeoutSeconds: TimeInterval = 20
    /// Pause before trying again after a failed attempt, so a failing link is
    /// not retried in a tight loop.
    static let retryDelaySeconds: TimeInterval = 2

    @Published private(set) var status: Status = .off
    @Published private(set) var log = PacketLog()

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    /// The last wristband that connected, kept so it can be reconnected directly.
    private var lastPeripheral: CBPeripheral?
    private var lastName = "the wristband"
    private var writeCharacteristic: CBCharacteristic?
    /// True from the Connect tap until the Disconnect tap.
    private var wantsConnection = false
    private var isReconnecting = false
    private var scanTimeout: DispatchWorkItem?
    private var retry: DispatchWorkItem?

    var isConnected: Bool {
        writeCharacteristic != nil && peripheral?.state == .connected
    }

    var isBusy: Bool {
        switch status {
        case .waitingForBluetooth, .scanning, .connecting, .connected, .reconnecting: return true
        case .off, .problem: return false
        }
    }

    /// Starts scanning. Only ever called from the Connect button.
    func connect() {
        wantsConnection = true
        isReconnecting = false
        if let central {
            if central.state == .poweredOn { startScan() } else { handle(state: central.state) }
        } else {
            status = .waitingForBluetooth
            central = CBCentralManager(delegate: self, queue: nil)
        }
    }

    /// Disconnects and stops any automatic reconnect.
    func disconnect() {
        wantsConnection = false
        isReconnecting = false
        cancelScanTimeout()
        cancelRetry()
        central?.stopScan()
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        if let lastPeripheral, lastPeripheral !== peripheral {
            central?.cancelPeripheralConnection(lastPeripheral)
        }
        peripheral = nil
        lastPeripheral = nil
        writeCharacteristic = nil
        status = .off
    }

    /// Sends a packet if a wristband is connected. Returns true if it was sent.
    @discardableResult
    func send(_ bytes: [UInt8], label: String) -> Bool {
        guard let peripheral, let characteristic = writeCharacteristic, peripheral.state == .connected else {
            return false
        }
        let type: CBCharacteristicWriteType =
            characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(Data(bytes), for: characteristic, type: type)
        log.append(bytes, label: label)
        return true
    }

    func clearLog() {
        log.clear()
    }

    // MARK: - Private

    private func startScan() {
        guard let central, wantsConnection, peripheral == nil else { return }
        status = isReconnecting ? .reconnecting(lastName) : .scanning
        // Scan without a service filter so devices that only advertise a
        // name (some Bangle.js and micro:bit builds) are still found.
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        cancelScanTimeout()
        // The first search gives up after 20 seconds. A search during an
        // automatic reconnect keeps going until the wristband is found.
        guard !isReconnecting else { return }
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.status == .scanning else { return }
            self.central?.stopScan()
            self.wantsConnection = false
            self.status = .problem("No wristband found. Check it is switched on and close by, then tap Connect again.")
        }
        scanTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.scanTimeoutSeconds, execute: timeout)
    }

    /// Tries to get the wristband back after a drop or a failed attempt.
    private func reconnect() {
        guard wantsConnection, let central else { return }
        isReconnecting = true
        writeCharacteristic = nil
        status = .reconnecting(lastName)
        guard central.state == .poweredOn else {
            status = .waitingForBluetooth
            return
        }
        if let known = lastPeripheral {
            // A pending CoreBluetooth connection completes whenever the
            // wristband comes back, with no time limit.
            peripheral = known
            known.delegate = self
            central.connect(known)
        } else {
            peripheral = nil
            startScan()
        }
    }

    private func scheduleReconnect() {
        cancelRetry()
        let work = DispatchWorkItem { [weak self] in self?.reconnect() }
        retry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelaySeconds, execute: work)
    }

    private func cancelRetry() {
        retry?.cancel()
        retry = nil
    }

    private func cancelScanTimeout() {
        scanTimeout?.cancel()
        scanTimeout = nil
    }

    private func handle(state: CBManagerState) {
        switch state {
        case .poweredOn:
            if wantsConnection {
                if isReconnecting { reconnect() } else { startScan() }
            }
        case .poweredOff:
            if wantsConnection {
                // Keep wanting the wristband; reconnect when Bluetooth is back.
                isReconnecting = true
                writeCharacteristic = nil
                status = .problem("Bluetooth is switched off on this iPhone. Turn it on and the app will look for the wristband again.")
            } else {
                status = .problem("Bluetooth is switched off on this iPhone. Turn it on, then tap Connect again.")
            }
        case .unauthorized:
            wantsConnection = false
            status = .problem("OpenHear Haptics is not allowed to use Bluetooth. You can allow it in the iPhone Settings app.")
        case .unsupported:
            wantsConnection = false
            status = .problem("This device does not support Bluetooth Low Energy.")
        case .resetting, .unknown:
            status = .waitingForBluetooth
        @unknown default:
            status = .waitingForBluetooth
        }
    }

    /// Gives up on the current device. If the person still wants the
    /// wristband, it tries again instead of stopping.
    private func fail(_ message: String) {
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        writeCharacteristic = nil
        if wantsConnection {
            scheduleReconnect()
        } else {
            status = .problem(message)
        }
    }

    static func matches(name: String?, advertisedServices: [CBUUID]) -> Bool {
        if advertisedServices.contains(uartService) { return true }
        guard let name else { return false }
        return namePrefixes.contains { name.hasPrefix($0) }
    }
}

extension WristbandBluetooth: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        handle(state: central.state)
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard self.peripheral == nil else { return }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard Self.matches(name: name, advertisedServices: services) else { return }
        central.stopScan()
        cancelScanTimeout()
        self.peripheral = peripheral
        if let name { lastName = name }
        peripheral.delegate = self
        status = .connecting(name ?? "wristband")
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        if let name = peripheral.name { lastName = name }
        peripheral.discoverServices([Self.uartService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral == self.peripheral || peripheral == lastPeripheral else { return }
        fail("Could not connect to the wristband. Tap Connect to try again.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral == self.peripheral || peripheral == lastPeripheral else { return }
        writeCharacteristic = nil
        if wantsConnection {
            lastPeripheral = peripheral
            self.peripheral = nil
            status = .reconnecting(lastName)
            reconnect()
        } else {
            self.peripheral = nil
            status = error == nil ? .off : .problem("The wristband disconnected. Tap Connect to try again.")
        }
    }
}

extension WristbandBluetooth: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.uartService }) else {
            fail("Connected, but the device has no UART service, so it cannot take OpenHear packets.")
            return
        }
        peripheral.discoverCharacteristics(nil, for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let writable = (service.characteristics ?? []).filter {
            $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse)
        }
        guard let chosen = writable.first(where: { $0.uuid == Self.preferredWriteCharacteristic }) ?? writable.first else {
            fail("Connected, but the device has nothing OpenHear can write to.")
            return
        }
        lastPeripheral = peripheral
        writeCharacteristic = chosen
        isReconnecting = false
        status = .connected(peripheral.name ?? "wristband")
    }
}
