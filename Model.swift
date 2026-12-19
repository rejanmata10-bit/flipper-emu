import SwiftUI
import UIKit

struct Node: Identifiable {
    let id = UUID()
    var title: String
    var icon = "circle"
    var kids: [Node] = []
    var busy: String? = nil          // set = this node is an "action" screen
    var result: [String] = []
    var toggle: String? = nil        // set = this row flips a setting
    var isAction: Bool { busy != nil }
}

func act(_ t: String, _ busy: String, _ r: [String]) -> Node { Node(title: t, busy: busy, result: r) }
func sub(_ t: String, icon: String = "circle", _ k: [Node]) -> Node { Node(title: t, icon: icon, kids: k) }
func tog(_ t: String, _ key: String) -> Node { Node(title: t, toggle: key) }

// All data below is made up. Nothing here touches real radio, NFC or USB hardware.
let rootTree: [Node] = [
    sub("Sub-GHz", icon: "antenna.radiowaves.left.and.right", [
        act("Read", "Listening 433.92", ["433.92 MHz AM650", "Princeton 24bit", "Key: A5C3F1"]),
        act("Read RAW", "Recording RAW", ["RAW 433.92 MHz", "1204 samples"]),
        sub("Saved", [act("Gate_01", "Emulating", ["Gate_01.sub", "Sent on 433.92"]),
                      act("Garage", "Emulating", ["Garage.sub", "Sent on 433.92"])]),
        act("Freq Analyzer", "Scanning", ["Peak 433.92 MHz", "RSSI -62 dBm"])]),
    sub("125 kHz RFID", icon: "wave.3.right", [
        act("Read", "Reading RFID", ["EM4100", "ID: 12 34 56 78 9A"]),
        sub("Saved", [act("Office", "Emulating", ["Office.rfid", "EM4100 emulated"])]),
        act("Add Manually", "Writing", ["Saved as", "RFID_001.rfid"])]),
    sub("NFC", icon: "dot.radiowaves.left.and.right", [
        act("Read", "Hold card near", ["MIFARE Classic 1K", "UID 04 A3 2B 1C", "Sectors 16/16"]),
        sub("Saved", [act("Badge", "Emulating", ["Badge.nfc", "UID 04 A3 2B 1C"])]),
        act("Detect Reader", "Waiting reader", ["No reader found"])]),
    sub("Infrared", icon: "tv", [
        sub("Universal", [act("TV Power", "Sending IR", ["NEC Samsung32", "Power sent"]),
                          act("Vol +", "Sending IR", ["NEC Samsung32", "Vol+ sent"]),
                          act("AC Power", "Sending IR", ["Daikin", "Power sent"])]),
        act("Learn Remote", "Point remote", ["Signal: NEC", "Addr 04 Cmd 08"])]),
    sub("GPIO", icon: "cpu", [
        tog("5V on GPIO", "5V"), tog("Pin A7 high", "A7"),
        act("USB-UART", "Bridging", ["Baud 115200", "No data"])]),
    sub("iButton", icon: "key", [
        act("Read", "Touch key", ["Dallas DS1990A", "ID 01 23 45 67 89 AB"]),
        sub("Saved", [act("Door_key", "Emulating", ["Door_key.ibtn", "Emulated"])])]),
    sub("Bad USB", icon: "keyboard", [
        act("Hello.txt", "Running script", ["Typed 12 chars", "Done"]),
        act("Notes.txt", "Running script", ["Typed 48 chars", "Done"])]),
    sub("Settings", icon: "gearshape", [
        tog("Backlight", "Backlight"), tog("Vibro", "Vibro"), tog("Sound", "Sound"),
        tog("WiFi Devboard", "Devboard")])
]

enum Key { case up, down, left, right, ok, back }
enum WifiAccess { case idle, connecting, pending, allowed, denied }

final class Flipper: ObservableObject {
    @Published var path: [Node] = [Node(title: "Main", kids: rootTree)]
    @Published var cursors: [Int] = [0]
    @Published var phase = 0   // action screens: 0 = busy, 1 = result
    @Published var wifi: WifiAccess = .idle
    var onWifiAllowed: (() -> Void)?   // set by the UI: runs the real iOS Wi-Fi/location request
    @Published var flags: [String: Bool] = ["Backlight": true, "Vibro": true, "Sound": false, "5V": false, "A7": false, "Devboard": true]

    var cur: Node { path[path.count - 1] }
    var cursor: Int {
        get { cursors[cursors.count - 1] }
        set { cursors[cursors.count - 1] = newValue }
    }

    func press(_ k: Key) {
        if flags["Vibro"] == true { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        if wifi == .pending {                       // permission dialog owns the keys
            if k == .ok { answer(true) } else if k == .back { answer(false) }
            return
        }
        if cur.isAction {
            if k == .back || (k == .ok && phase == 1) { pop() }
            return
        }
        let n = cur.kids.count
        let root = path.count == 1
        switch k {
        case .up: cursor = (cursor - 1 + n) % n
        case .down: cursor = (cursor + 1) % n
        case .left: if root { cursor = (cursor - 1 + n) % n } else { pop() }
        case .right: if root { cursor = (cursor + 1) % n } else { select(cur.kids[cursor]) }
        case .ok: select(cur.kids[cursor])
        case .back: pop()
        }
    }

    func select(_ n: Node) {
        if let t = n.toggle { setFlag(t, !(flags[t] ?? false)); return }
        path.append(n); cursors.append(0); phase = 0
        if n.isAction {
            let id = n.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                if let s = self, s.cur.id == id { s.phase = 1 }
            }
        }
    }

    func setFlag(_ k: String, _ v: Bool) {
        flags[k] = v
        if k == "Devboard" && !v { forgetWifi() }
    }

    func forgetWifi() { wifi = .idle }

    // The companion app asks for Wi-Fi: after a short "connecting" delay the Flipper shows the permission dialog.
    func requestWifi() {
        guard flags["Devboard"] == true, wifi != .connecting, wifi != .pending else { return }
        wifi = .connecting
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let s = self, s.wifi == .connecting else { return }
            s.wifi = .pending
            if s.flags["Vibro"] == true { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        }
    }

    func answer(_ allow: Bool) {
        guard wifi == .pending else { return }
        wifi = allow ? .allowed : .denied
        if flags["Vibro"] == true { UINotificationFeedbackGenerator().notificationOccurred(allow ? .success : .error) }
        if allow { onWifiAllowed?() }
    }

    func pop() {
        guard path.count > 1 else { return }
        path.removeLast(); cursors.removeLast()
    }
}
