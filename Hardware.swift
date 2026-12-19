import SwiftUI
import CoreLocation
import CoreBluetooth
import NetworkExtension
import Network

// MARK: - Real Wi-Fi information (what iOS lets an app see)
// iOS does NOT let apps list nearby networks. An app can only read the network the phone is on,
// and only with the Wi-Fi Info entitlement plus the user's (precise) location permission.
final class WifiProbe: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var onWifi = false
    @Published var ssid: String?
    @Published var bssid: String?
    @Published var security: String?
    @Published var ip: String?
    @Published var locationDenied = false
    @Published var asked = false

    private let lm = CLLocationManager()
    private let monitor = NWPathMonitor()

    override init() {
        super.init()
        lm.delegate = self
        monitor.pathUpdateHandler = { [weak self] p in
            DispatchQueue.main.async {
                self?.onWifi = p.status == .satisfied && p.usesInterfaceType(.wifi)
                self?.ip = Self.wifiAddress()
            }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    // Shows the real iOS location prompt the first time.
    func requestAccess() {
        asked = true
        switch lm.authorizationStatus {
        case .notDetermined: lm.requestWhenInUseAuthorization()
        case .denied, .restricted: locationDenied = true
        default: locationDenied = false; refresh()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: locationDenied = false; refresh()
        case .denied, .restricted: locationDenied = true
        default: break
        }
    }

    func refresh() {
        ip = Self.wifiAddress()
        NEHotspotNetwork.fetchCurrent { [weak self] net in
            DispatchQueue.main.async {
                self?.ssid = net?.ssid
                self?.bssid = net?.bssid
                if let n = net {
                    let t = String(describing: n.securityType)
                    self?.security = t.prefix(1).uppercased() + t.dropFirst()
                } else { self?.security = nil }
            }
        }
    }

    static func wifiAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = p {
            let i = cur.pointee
            if let ad = i.ifa_addr, ad.pointee.sa_family == UInt8(AF_INET), String(cString: i.ifa_name) == "en0" {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(ad, socklen_t(ad.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                return String(cString: host)
            }
            p = i.ifa_next
        }
        return nil
    }
}

// MARK: - Real Bluetooth LE (scan for a Flipper, connect, read battery + device info)
struct BLEDevice: Identifiable {
    let id: UUID
    var name: String
    var rssi: Int
    let peripheral: CBPeripheral
}

final class BLE: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var scanning = false
    @Published var devices: [BLEDevice] = []
    @Published var connectedName: String?
    @Published var battery: Int?
    @Published var info: [String: String] = [:]
    @Published var status = ""

    private var central: CBCentralManager?
    private var connected: CBPeripheral?
    private var wantScan = false

    // Creating the manager is what triggers the real iOS Bluetooth permission prompt.
    func start() {
        wantScan = true
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }
        else if central?.state == .poweredOn { beginScan() }
    }

    func stop() { central?.stopScan(); scanning = false; wantScan = false }

    private func beginScan() {
        devices = []; scanning = true; status = ""
        central?.scanForPeripherals(withServices: nil)
    }

    func connect(_ d: BLEDevice) {
        stop()
        status = "Connecting to \(d.name)…"
        connected = d.peripheral; connectedName = d.name
        d.peripheral.delegate = self
        central?.connect(d.peripheral)
    }

    func disconnect() {
        if let p = connected { central?.cancelPeripheralConnection(p) }
        reset(); status = ""
    }

    private func reset() { connected = nil; connectedName = nil; battery = nil; info = [:] }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn: if wantScan { beginScan() }
        case .poweredOff: status = "Bluetooth is turned off"; scanning = false
        case .unauthorized: status = "Bluetooth permission denied. Enable it in Settings."; scanning = false
        case .unsupported: status = "Bluetooth LE is not supported on this device"; scanning = false
        default: break
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? p.name
        guard let n = name, !n.isEmpty else { return }
        if let i = devices.firstIndex(where: { $0.id == p.identifier }) {
            devices[i].rssi = RSSI.intValue
        } else {
            devices.append(BLEDevice(id: p.identifier, name: n, rssi: RSSI.intValue, peripheral: p))
        }
        devices.sort { a, b in
            let ka = a.name.hasPrefix("Flipper") ? 0 : 1, kb = b.name.hasPrefix("Flipper") ? 0 : 1
            return ka != kb ? ka < kb : a.rssi > b.rssi
        }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        status = "Connected. Reading device info…"
        p.discoverServices([CBUUID(string: "180A"), CBUUID(string: "180F")])   // Device Information, Battery
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        reset(); status = "Connection failed"
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if connected === p { reset(); status = "Disconnected" }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] where ch.properties.contains(.read) { p.readValue(for: ch) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let d = ch.value else { return }
        let text = String(data: d, encoding: .utf8)?.trimmingCharacters(in: CharacterSet.controlCharacters.union(.whitespaces))
        status = ""
        switch ch.uuid.uuidString {
        case "2A19": battery = Int(d.first ?? 0)
        case "2A29": info["Manufacturer"] = text
        case "2A24": info["Model"] = text
        case "2A26": info["Firmware"] = text
        case "2A27": info["Hardware"] = text
        default: break
        }
    }
}
