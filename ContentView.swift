import SwiftUI

// The 128x64 "OLED" screen, drawn at its native logical size and scaled up by ContentView.
struct LCD: View {
    @ObservedObject var f: Flipper
    let font = Font.system(size: 9, weight: .bold, design: .monospaced)
    var bg: Color {
        f.flags["Backlight"] == true ? Color(red: 1, green: 0.51, blue: 0) : Color(red: 0.62, green: 0.62, blue: 0.58)
    }

    var body: some View {
        ZStack {
            bg
            Group {
                if f.cur.isAction { actionView }
                else if f.path.count == 1 { carousel }
                else { list }
            }
            .foregroundColor(.black)
            if f.wifi == .pending { promptView.foregroundColor(.black) }
        }
        .frame(width: 128, height: 64)
        .clipped()
    }

    // On-screen notification from the Wi-Fi devboard: OK = Allow, Back = Deny.
    var promptView: some View {
        VStack(spacing: 2) {
            Image(systemName: "wifi").font(.system(size: 12, weight: .bold))
            Text("Allow app to access").font(font)
            Text("Wi-Fi networks?").font(font)
            HStack(spacing: 4) {
                Text("Back Deny").padding(.horizontal, 3)
                    .overlay(Rectangle().stroke(Color.black, lineWidth: 1))
                Text("OK Allow").padding(.horizontal, 3)
                    .background(Color.black).foregroundColor(bg)
            }
            .font(.system(size: 7.5, weight: .bold, design: .monospaced))
        }
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(bg)
        .overlay(Rectangle().stroke(Color.black, lineWidth: 2))
    }

    func icon(_ n: String, _ s: CGFloat) -> some View {
        Image(systemName: n).font(.system(size: s, weight: .semibold)).frame(width: 32, height: 32)
    }

    var carousel: some View {
        let items = f.cur.kids
        let i = f.cursor
        return VStack(spacing: 4) {
            HStack(spacing: 12) {
                icon(items[(i + items.count - 1) % items.count].icon, 15).opacity(0.35)
                icon(items[i].icon, 30)
                icon(items[(i + 1) % items.count].icon, 15).opacity(0.35)
            }
            Text(items[i].title).font(font)
        }
    }

    var list: some View {
        let kids = f.cur.kids
        let first = max(0, min(f.cursor - 1, kids.count - 4))
        return VStack(spacing: 0) {
            Text(f.cur.title.uppercased()).font(font)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).frame(height: 12)
            Rectangle().frame(height: 1)
            ForEach(first..<min(first + 4, kids.count), id: \.self) { idx in
                row(kids[idx], idx == f.cursor)
            }
            Spacer(minLength: 0)
        }
    }

    func row(_ n: Node, _ sel: Bool) -> some View {
        HStack {
            Text(n.title)
            Spacer()
            if let t = n.toggle { Text(f.flags[t] == true ? "ON" : "OFF") }
            else if !n.kids.isEmpty { Text("›") }
        }
        .font(font).padding(.horizontal, 4).frame(height: 12)
        .background(sel ? Color.black : Color.clear)
        .foregroundColor(sel ? bg : .black)
    }

    var actionView: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(f.cur.title.uppercased()).font(font)
            Rectangle().frame(height: 1)
            if f.phase == 0 {
                TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    VStack(spacing: 6) {
                        Text(f.cur.busy ?? "").font(font)
                        HStack(spacing: 2) {
                            ForEach(0..<24, id: \.self) { i in
                                Rectangle().frame(width: 3, height: 4 + 16 * abs(CGFloat(sin(t * 6 + Double(i) * 0.5))))
                            }
                        }.frame(height: 22)
                    }.frame(maxWidth: .infinity)
                }
            } else {
                ForEach(f.cur.result, id: \.self) { Text($0).font(font) }
                Spacer(minLength: 0)
                Text("SIMULATED · OK to close").font(.system(size: 6.5, design: .monospaced))
            }
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct ContentView: View {
    @StateObject private var f = Flipper()
    @StateObject private var wifi = WifiProbe()
    @StateObject private var ble = BLE()
    @State private var showApp = false
    private let orange = Color(red: 1, green: 0.51, blue: 0)

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width * 0.5 / 128, g.size.height * 0.7 / 64)
            let d = min(g.size.height * 0.6, g.size.width * 0.23)
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea()
                HStack(spacing: 18) {
                    LCD(f: f)
                        .scaleEffect(s, anchor: .topLeading)
                        .frame(width: 128 * s, height: 64 * s)
                        .clipShape(RoundedRectangle(cornerRadius: 5 * s))
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black))
                        .contentShape(Rectangle())
                        .onTapGesture { f.press(.ok) }          // tap screen = OK
                        .gesture(swipe)                          // swipe screen = D-pad direction
                    pad(d)
                    VStack { appButton(d * 0.3); Spacer(); backButton(d * 0.3) }.frame(height: d)
                }
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 30).fill(orange))
            }
            .onAppear { f.onWifiAllowed = { wifi.requestAccess() } }
            .fullScreenCover(isPresented: $showApp) { CompanionApp(f: f, wifi: wifi, ble: ble) }
        }
    }

    var swipe: some Gesture {
        DragGesture(minimumDistance: 14).onEnded { v in
            let dx = v.translation.width, dy = v.translation.height
            if abs(dx) > abs(dy) { f.press(dx > 0 ? .right : .left) }
            else { f.press(dy > 0 ? .down : .up) }
        }
    }

    func pad(_ d: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(white: 0.96))
            key("chevron.up", .up, 0, -d * 0.32, d)
            key("chevron.down", .down, 0, d * 0.32, d)
            key("chevron.left", .left, -d * 0.32, 0, d)
            key("chevron.right", .right, d * 0.32, 0, d)
            Button { f.press(.ok) } label: {
                Circle().fill(Color(white: 0.82)).frame(width: d * 0.28, height: d * 0.28)
            }
        }
        .frame(width: d, height: d)
    }

    func key(_ name: String, _ k: Key, _ x: CGFloat, _ y: CGFloat, _ d: CGFloat) -> some View {
        Button { f.press(k) } label: {
            Image(systemName: name).font(.system(size: d * 0.13, weight: .bold)).foregroundColor(.black)
                .frame(width: d * 0.3, height: d * 0.3).contentShape(Rectangle())
        }
        .offset(x: x, y: y)
    }

    func appButton(_ d: CGFloat) -> some View {
        Button { showApp = true } label: {
            Image(systemName: "iphone").font(.system(size: d * 0.4, weight: .bold)).foregroundColor(.black)
                .frame(width: d, height: d).background(Circle().fill(Color(white: 0.96)))
        }
    }

    func backButton(_ d: CGFloat) -> some View {
        Button { f.press(.back) } label: {
            Image(systemName: "arrow.uturn.backward").font(.system(size: d * 0.4, weight: .bold)).foregroundColor(.black)
                .frame(width: d, height: d).background(Circle().fill(Color(white: 0.96)))
        }
    }
}
