import Foundation
@preconcurrency import CoreBluetooth
import Observation

struct DiscoveredPencil: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var isLikelyApplePencil: Bool
    var isAppleDevice: Bool
    var manufacturerHex: String
    var lastSeen: Date
}

struct GATTServiceSummary: Identifiable, Equatable {
    let id: String
    let uuid: String
    let characteristics: [String]
}

@Observable
@MainActor
final class PencilBluetoothManager: NSObject {
    static let batteryServiceUUID = CBUUID(string: "180F")
    static let batteryLevelCharUUID = CBUUID(string: "2A19")
    static let deviceInfoServiceUUID = CBUUID(string: "180A")
    static let hidServiceUUID = CBUUID(string: "1812")
    static let firmwareRevCharUUID = CBUUID(string: "2A26")
    static let hardwareRevCharUUID = CBUUID(string: "2A27")
    static let modelNumberCharUUID = CBUUID(string: "2A24")

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var activePeripheral: CBPeripheral?

    var bluetoothState: CBManagerState = .unknown
    var isScanning = false
    var showAllDevices = false
    var discovered: [DiscoveredPencil] = []
    var connectedID: UUID?
    var connectedName: String?
    var connectionStatus = "Ready to scan"
    var batteryLevel: Int?
    var firmwareVersion: String?
    var modelNumber: String?
    var services: [GATTServiceSummary] = []
    var autoReconnect = true
    var logs: [String] = []

    override init() {
        super.init()
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionShowPowerAlertKey: true]
        )
    }

    var filteredDevices: [DiscoveredPencil] {
        let list = showAllDevices ? discovered : discovered.filter { $0.isLikelyApplePencil || $0.isAppleDevice }
        return list.sorted { a, b in
            if a.isLikelyApplePencil != b.isLikelyApplePencil { return a.isLikelyApplePencil }
            return a.rssi > b.rssi
        }
    }

    func startScan() {
        guard let central, central.state == .poweredOn else {
            log("Bluetooth is not powered on.")
            return
        }
        discovered.removeAll()
        isScanning = true
        connectionStatus = "Scanning for Apple Pencil…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        log("Started BLE scan (all services, live RSSI).")
    }

    func stopScan() {
        central?.stopScan()
        isScanning = false
        if connectedID == nil { connectionStatus = "Scan stopped" }
        log("Stopped BLE scan.")
    }

    func connect(to device: DiscoveredPencil) {
        guard let central, let peripheral = peripherals[device.id] else { return }
        if isScanning { central.stopScan(); isScanning = false }
        activePeripheral = peripheral
        peripheral.delegate = self
        connectionStatus = "Connecting to \(device.name)… (PIN: 1234)"
        log("Connecting to \(device.name) [\(device.id.uuidString.prefix(8))]…")
        central.connect(peripheral, options: [
            CBConnectPeripheralOptionNotifyOnConnectionKey: true,
            CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
        ])
    }

    func disconnect() {
        guard let central, let peripheral = activePeripheral else { return }
        autoReconnect = false
        central.cancelPeripheralConnection(peripheral)
        log("Disconnecting from \(peripheral.name ?? "device")…")
    }

    func refreshServices() {
        guard let peripheral = activePeripheral, peripheral.state == .connected else { return }
        services.removeAll()
        peripheral.discoverServices(nil)
        log("Rediscovering GATT services…")
    }

    private func log(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        logs.insert("[\(formatter.string(from: Date()))] \(message)", at: 0)
        if logs.count > 60 { logs.removeLast(logs.count - 60) }
    }
}

extension PencilBluetoothManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            let state = central.state
            self.bluetoothState = state
            switch state {
            case .poweredOn:
                self.connectionStatus = "Bluetooth Ready"
                self.log("Bluetooth powered on.")
                self.startScan()
            case .poweredOff:
                self.connectionStatus = "Bluetooth Off"
                self.isScanning = false
            case .unauthorized:
                self.connectionStatus = "Bluetooth Permission Denied"
            case .unsupported:
                self.connectionStatus = "BLE Unsupported"
            default:
                self.connectionStatus = "Initializing Bluetooth…"
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let rssiVal = RSSI.intValue
        guard rssiVal < 0, rssiVal > -105 else { return }
        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let mfgData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        MainActor.assumeIsolated {
            let advName = localName ?? peripheral.name ?? "Unnamed BLE Device"
            let isApple: Bool
            let mfgHex: String
            if let mfgData, mfgData.count >= 2 {
                // Apple Company Identifier = 0x004C (little-endian: 0x4C, 0x00)
                isApple = mfgData[0] == 0x4C && mfgData[1] == 0x00
                mfgHex = mfgData.prefix(12).map { String(format: "%02X", $0) }.joined(separator: " ")
            } else {
                isApple = false
                mfgHex = ""
            }
            let lower = advName.lowercased()
            let isPencil = lower.contains("apple pencil") || lower.contains("pencil")
            let id = peripheral.identifier

            self.peripherals[id] = peripheral
            let item = DiscoveredPencil(
                id: id,
                name: advName,
                rssi: rssiVal,
                isLikelyApplePencil: isPencil,
                isAppleDevice: isApple,
                manufacturerHex: mfgHex,
                lastSeen: Date()
            )
            if let idx = self.discovered.firstIndex(where: { $0.id == id }) {
                self.discovered[idx] = item
            } else {
                self.discovered.append(item)
                if isPencil { self.log("Found \(advName) (RSSI \(rssiVal) dBm)") }
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            let id = peripheral.identifier
            let name = peripheral.name ?? "Apple Pencil"
            self.connectedID = id
            self.connectedName = name
            self.connectionStatus = "Connected to \(name)"
            self.services.removeAll()
            self.log("Connected to \(name). Discovering services to trigger pairing/bond…")
            peripheral.delegate = self
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            let msg = error?.localizedDescription ?? "Unknown error"
            self.connectionStatus = "Failed to connect: \(msg)"
            self.log("Connection failed: \(msg)")
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            let name = peripheral.name ?? "Apple Pencil"
            let msg = error?.localizedDescription
            self.connectedID = nil
            self.batteryLevel = nil
            self.connectionStatus = msg == nil ? "Disconnected" : "Disconnected: \(msg!)"
            self.log("Disconnected from \(name)\(msg.map { " (\($0))" } ?? "").")
            if self.autoReconnect, let active = self.activePeripheral {
                self.log("Auto-reconnecting to \(name)…")
                self.central?.connect(active, options: nil)
            }
        }
    }
}

extension PencilBluetoothManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            if let error { self.log("Service discovery error: \(error.localizedDescription)"); return }
            let foundServices = peripheral.services ?? []
            self.log("Discovered \(foundServices.count) GATT service(s).")
            for service in foundServices {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            let chars = service.characteristics ?? []
            let serviceUUID = service.uuid.uuidString
            let charUUIDs = chars.map { $0.uuid.uuidString }
            let summary = GATTServiceSummary(id: serviceUUID, uuid: serviceUUID, characteristics: charUUIDs)
            if let idx = self.services.firstIndex(where: { $0.id == serviceUUID }) {
                self.services[idx] = summary
            } else {
                self.services.append(summary)
            }
            for ch in chars {
                if ch.uuid == Self.batteryLevelCharUUID ||
                   ch.uuid == Self.firmwareRevCharUUID ||
                   ch.uuid == Self.hardwareRevCharUUID ||
                   ch.uuid == Self.modelNumberCharUUID {
                    peripheral.readValue(for: ch)
                }
                if ch.properties.contains(.notify) {
                    peripheral.setNotifyValue(true, for: ch)
                }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            guard let data = characteristic.value, !data.isEmpty else { return }
            let uuid = characteristic.uuid
            if uuid == Self.batteryLevelCharUUID {
                self.batteryLevel = Int(data[0])
                self.log("Battery level: \(data[0])%")
            } else if uuid == Self.firmwareRevCharUUID, let s = String(data: data, encoding: .utf8) {
                self.firmwareVersion = s
                self.log("Firmware: \(s)")
            } else if uuid == Self.modelNumberCharUUID, let s = String(data: data, encoding: .utf8) {
                self.modelNumber = s
                self.log("Model: \(s)")
            }
        }
    }
}
