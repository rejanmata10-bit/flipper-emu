import SwiftUI

// Flipper-style companion app. Wi-Fi and Bluetooth sections use real iOS APIs.
struct CompanionApp: View {
    @ObservedObject var f: Flipper
    @ObservedObject var wifi: WifiProbe
    @ObservedObject var ble: BLE
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    private let orange = Color(red: 1, green: 0.51, blue: 0)

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 20) {
                tabButton(0, "cpu", "Device")
                tabButton(1, "square.grid.2x2", "Hub")
                tabButton(2, "gearshape", "Options")
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundColor(.gray)
                }
            }
            .padding(.vertical, 16).frame(width: 84).background(Color(white: 0.11))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch tab {
                    case 0: device
                    case 1: hub
                    default: options
                    }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(white: 0.06).ignoresSafeArea())
        .foregroundColor(.white)
        .statusBarHidden(true)
    }

    func tabButton(_ i: Int, _ icon: String, _ title: String) -> some View {
        Button { tab = i } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 22))
                Text(title).font(.system(size: 10, weight: .semibold))
            }
            .foregroundColor(tab == i ? orange : .gray)
        }
    }

    func card<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { c() }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.13)))
    }

    func line(_ k: String, _ v: String?) -> some View {
        HStack { Text(k).foregroundColor(.gray); Spacer(); Text(v ?? "—") }.font(.callout)
    }

    // MARK: Device tab
    var device: some View {
        HStack(alignment: .top, spacing: 16) {
            card {
                if let name = ble.connectedName {
                    Text(name).font(.title2.bold())
                    Label(ble.battery == nil && ble.info.isEmpty ? "Connecting…" : "Connected over Bluetooth",
                          systemImage: "checkmark.circle.fill").foregroundColor(.green)
                    line("Battery", ble.battery.map { "\($0)%" })
                    line("Firmware", ble.info["Firmware"])
                    line("Hardware", ble.info["Hardware"])
                } else {
                    Text("No Flipper connected").font(.title2.bold())
                    Text("Hub → Bluetooth → Scan, then tap your Flipper.").font(.footnote).foregroundColor(.gray)
                }
                if f.wifi == .pending {
                    Text("Confirm Wi-Fi access on the Flipper screen").font(.footnote.bold()).foregroundColor(orange)
                }
            }
            VStack(spacing: 8) {
                LCD(f: f)
                    .scaleEffect(2, anchor: .topLeading)
                    .frame(width: 256, height: 128)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Text("Emulator screen").font(.caption2).foregroundColor(.gray)
                if f.wifi == .pending {
                    HStack(spacing: 12) {
                        Button("Deny") { f.answer(false) }.buttonStyle(.bordered)
                        Button("Allow") { f.answer(true) }.buttonStyle(.borderedProminent).tint(orange)
                    }
                }
            }
        }
    }

    // MARK: Hub tab
    var wifiStatus: String {
        if f.flags["Devboard"] != true { return "No devboard detected (enable in Options)" }
        switch f.wifi {
        case .idle: return "Not connected"
        case .connecting: return "Connecting to devboard…"
        case .pending: return "Waiting for permission on Flipper…"
        case .allowed: return "Access allowed"
        case .denied: return "Access denied"
        }
    }

    @ViewBuilder var wifiAction: some View {
        switch f.wifi {
        case .idle, .denied:
            Button(f.wifi == .denied ? "Try again" : "Connect") { f.requestWifi() }
                .buttonStyle(.borderedProminent).tint(orange).disabled(f.flags["Devboard"] != true)
        case .connecting, .pending:
            ProgressView()
        case .allowed:
            Button("Refresh") { wifi.requestAccess() }.buttonStyle(.bordered)
        }
    }

    var hub: some View {
        VStack(alignment: .leading, spacing: 14) {
            card {
                HStack {
                    Image(systemName: "wifi").font(.title2).foregroundColor(orange)
                    VStack(alignment: .leading) {
                        Text("Wi-Fi Devboard").font(.headline)
                        Text(wifiStatus).font(.footnote).foregroundColor(.gray)
                    }
                    Spacer()
                    wifiAction
                }
                if f.wifi == .allowed {
                    line("This iPhone's Wi-Fi", wifi.onWifi ? "Connected" : "Not on Wi-Fi")
                    line("Network name", wifi.ssid)
                    line("BSSID", wifi.bssid)
                    line("Security", wifi.security)
                    line("IP address", wifi.ip)
                    if wifi.locationDenied {
                        Text("Location is denied, so iOS hides the network name. Turn it on in Settings > Flipper Emu.")
                            .font(.footnote).foregroundColor(orange)
                    } else if wifi.asked && wifi.ssid == nil && wifi.onWifi {
                        Text("Name hidden: iOS only reveals it to apps signed with the Access WiFi Information capability, and the location prompt must be allowed with Precise Location on.")
                            .font(.footnote).foregroundColor(orange)
                    }
                    Text("iOS doesn't let apps list nearby networks, so only the network this iPhone is on can be shown.")
                        .font(.caption).foregroundColor(.gray)
                }
            }
            card {
                HStack {
                    Image(systemName: "dot.radiowaves.left.and.right").font(.title2).foregroundColor(orange)
                    VStack(alignment: .leading) {
                        Text("Bluetooth").font(.headline)
                        Text(ble.status.isEmpty ? (ble.scanning ? "Scanning…" : "Find your Flipper") : ble.status)
                            .font(.footnote).foregroundColor(.gray)
                    }
                    Spacer()
                    if ble.connectedName != nil {
                        Button("Disconnect") { ble.disconnect() }.buttonStyle(.bordered)
                    } else if ble.scanning {
                        Button("Stop") { ble.stop() }.buttonStyle(.bordered)
                    } else {
                        Button("Scan") { ble.start() }.buttonStyle(.borderedProminent).tint(orange)
                    }
                }
                if ble.connectedName != nil {
                    line("Battery", ble.battery.map { "\($0)%" })
                    line("Manufacturer", ble.info["Manufacturer"])
                    line("Model", ble.info["Model"])
                    line("Firmware", ble.info["Firmware"])
                } else {
                    ForEach(ble.devices) { d in
                        Button { ble.connect(d) } label: {
                            HStack {
                                Image(systemName: d.name.hasPrefix("Flipper") ? "star.fill" : "circle.dotted")
                                    .foregroundColor(d.name.hasPrefix("Flipper") ? orange : .gray)
                                Text(d.name)
                                Spacer()
                                Text("\(d.rssi) dBm").foregroundColor(.gray)
                            }
                            .font(.callout).foregroundColor(.white)
                        }
                    }
                }
            }
        }
    }

    // MARK: Options tab
    var options: some View {
        card {
            Toggle("Wi-Fi devboard attached", isOn: Binding(
                get: { f.flags["Devboard"] == true },
                set: { f.setFlag("Devboard", $0) }))
            Button("Forget Wi-Fi permission") { f.forgetWifi() }.foregroundColor(.red)
            Text("Wi-Fi and Bluetooth readings here come from your iPhone. The menus on the emulator screen are still a simulation.")
                .font(.footnote).foregroundColor(.gray)
        }
    }
}
