import AppKit
import Carbon
import ServiceManagement
import SwiftUI

// MARK: - Preferences

final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    @Published var historyLimit: Int { didSet { d.set(historyLimit, forKey: "historyLimit") } }
    @Published var captureImages: Bool { didSet { d.set(captureImages, forKey: "captureImages") } }
    @Published var pasteDirectly: Bool { didSet { d.set(pasteDirectly, forKey: "pasteDirectly") } }
    @Published var soundsEnabled: Bool { didSet { d.set(soundsEnabled, forKey: "soundsEnabled") } }
    @Published var volume: Double { didSet { d.set(volume, forKey: "volume"); Sound.shared.applyVolume() } }
    @Published var hotKeyCode: Int { didSet { d.set(hotKeyCode, forKey: "hotKeyCode") } }
    @Published var hotKeyMods: Int { didSet { d.set(hotKeyMods, forKey: "hotKeyMods") } }
    @Published var hotKeyLabel: String { didSet { d.set(hotKeyLabel, forKey: "hotKeyLabel") } }

    static let limits = [100, 300, 500, 1000]

    private init() {
        d.register(defaults: [
            "historyLimit": 300, "captureImages": true, "pasteDirectly": true, "soundsEnabled": true,
            "volume": 0.6, "hotKeyCode": kVK_ANSI_V, "hotKeyMods": cmdKey | shiftKey, "hotKeyLabel": "⌘ ⇧ V",
        ])
        historyLimit = d.integer(forKey: "historyLimit")
        captureImages = d.bool(forKey: "captureImages")
        pasteDirectly = d.bool(forKey: "pasteDirectly")
        soundsEnabled = d.bool(forKey: "soundsEnabled")
        volume = d.double(forKey: "volume")
        hotKeyCode = d.integer(forKey: "hotKeyCode")
        hotKeyMods = d.integer(forKey: "hotKeyMods")
        hotKeyLabel = d.string(forKey: "hotKeyLabel") ?? "⌘ ⇧ V"
    }

    var hotKeyDisplay: String { hotKeyLabel.replacingOccurrences(of: " ", with: "") }
}

enum KeyNames {
    private static let names: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B", 12: "Q",
        13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5",
        24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I",
        35: "P", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M",
        47: ".", 50: "`", 49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 117: "⌦",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9",
        109: "F10", 103: "F11", 111: "F12", 123: "←", 124: "→", 125: "↓", 126: "↑",
    ]

    static func label(code: UInt16, flags: NSEvent.ModifierFlags) -> String? {
        guard let key = names[code] else { return nil }
        var parts: [String] = []
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option) { parts.append("⌥") }
        if flags.contains(.shift) { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }
        parts.append(key)
        return parts.joined(separator: " ")
    }

    static func carbon(_ f: NSEvent.ModifierFlags) -> Int {
        var m = 0
        if f.contains(.command) { m |= cmdKey }
        if f.contains(.shift) { m |= shiftKey }
        if f.contains(.option) { m |= optionKey }
        if f.contains(.control) { m |= controlKey }
        return m
    }
}

// MARK: - Window

final class SettingsController {
    private var window: NSWindow?
    private let store: HistoryStore

    init(store: HistoryStore) { self.store = store }

    func show() {
        if window == nil {
            // Measure the natural height, then cap it to the screen; content scrolls if it doesn't fit.
            let natural = NSHostingView(rootView: SettingsView(prefs: .shared, store: store)).fittingSize
            let maxH = (NSScreen.main?.visibleFrame.height ?? 800) - 40
            let size = NSSize(width: natural.width, height: min(natural.height, maxH))
            let host = NSHostingView(rootView:
                ScrollView(.vertical, showsIndicators: false) { SettingsView(prefs: .shared, store: store) }
                    .background(PanelBackground())
            )
            host.sizingOptions = []
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = NSColor(red: 0x0B / 255, green: 0x0B / 255, blue: 0x0D / 255, alpha: 1)
            w.isReleasedWhenClosed = false
            w.contentView = host
            w.center()
            window = w
        }
        // macOS uses cooperative activation now: request focus, but also force the window on screen
        // so it never opens hidden behind other apps.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}

// MARK: - View

/// View state lives in an ObservableObject: on the macOS 27 SDK `@State` is a macro that
/// needs Xcode's compiler plugins, and this project builds with the Command Line Tools only.
final class SettingsState: ObservableObject {
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError = false
    @Published var axGranted = Paster.canAutoPaste
    @Published var diskUsage = "—"
    @Published var itemCount = 0
    @Published var confirmClear = false
}

struct SettingsView: View {
    @ObservedObject var prefs: Prefs
    let store: HistoryStore
    @StateObject private var state = SettingsState()
    private let poll = Timer.publish(every: 1.2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 0) {
                    Text("stash").font(.system(size: 13, weight: .heavy)).tracking(-0.3).foregroundStyle(Theme.text2)
                    Text(".").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.champagne)
                }
                Text("Settings").font(.system(size: 26, weight: .heavy)).tracking(-0.8).foregroundStyle(Theme.text1)
                Text("Make it yours.").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text3)
            }
            .padding(.top, 30)

            SettingsCard(title: "General") {
                SettingsRow("Shortcut", "Opens Stash from anywhere") { HotKeyRecorder(prefs: prefs) }
                Hairline()
                SettingsRow("Launch at login", state.loginError ? "Move Stash to /Applications first" : "Start quietly in the background") {
                    PillToggle(isOn: Binding(get: { state.launchAtLogin }, set: setLogin))
                }
            }

            SettingsCard(title: "Pasting") {
                SettingsRow("Paste on ↩", prefs.pasteDirectly ? "Pastes straight into your app" : "Only copies — you press ⌘V") {
                    PillToggle(isOn: $prefs.pasteDirectly)
                }
                Hairline()
                SettingsRow("Accessibility", "Required for pasting into other apps") {
                    if state.axGranted {
                        StatusChip(text: "GRANTED", icon: "checkmark")
                    } else {
                        CapsuleButton(title: "Grant access") {
                            Paster.requestAccessibility()
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
            }

            SettingsCard(title: "History") {
                SettingsRow("Keep last", "Pinned items are always kept") {
                    Segmented(options: Prefs.limits, selection: $prefs.historyLimit) { "\($0)" }
                }
                Hairline()
                SettingsRow("Save images", "Screenshots and copied images") { PillToggle(isOn: $prefs.captureImages) }
                Hairline()
                SettingsRow("Storage", "\(state.itemCount) items  ·  \(state.diskUsage) on disk") {
                    CapsuleButton(title: state.confirmClear ? "Tap to confirm" : "Clear history", destructive: true) {
                        if state.confirmClear {
                            withAnimation(Theme.springPop) { store.clearUnpinned(); state.confirmClear = false }
                            Sound.play(.remove)
                            refreshUsage(after: 0.6)
                        } else {
                            withAnimation(Theme.springPop) { state.confirmClear = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { withAnimation { state.confirmClear = false } }
                        }
                    }
                }
            }

            SettingsCard(title: "Sound") {
                SettingsRow("Sound effects", "Tiny cues for open, paste and pin") { PillToggle(isOn: $prefs.soundsEnabled) }
                Hairline()
                SettingsRow("Volume", nil) {
                    LineSlider(value: $prefs.volume) { Sound.play(.paste) }
                        .opacity(prefs.soundsEnabled ? 1 : 0.35)
                        .allowsHitTesting(prefs.soundsEnabled)
                }
            }

            Text("Version 1.1  ·  Built for speed")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text3)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 26)
        .frame(width: 560)
        .background(PanelBackground())
        .environment(\.colorScheme, .dark)
        .onAppear { refreshUsage(after: 0) }
        .onReceive(poll) { _ in
            let g = Paster.canAutoPaste
            if g != state.axGranted { withAnimation(Theme.springPop) { state.axGranted = g } }
            let login = SMAppService.mainApp.status == .enabled
            if login != state.launchAtLogin { state.launchAtLogin = login } // only publish real changes
        }
        .onChange(of: prefs.historyLimit) { store.applyLimit(); refreshUsage(after: 0.6) }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            state.launchAtLogin = on
            state.loginError = false
        } catch {
            withAnimation { state.loginError = true }
        }
    }

    private func refreshUsage(after delay: Double) {
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) {
            let usage = Self.folderSize(Paths.root)
            DispatchQueue.main.async {
                state.diskUsage = Fmt.bytes(usage)
                state.itemCount = store.items.count
            }
        }
    }

    private static func folderSize(_ url: URL) -> Int {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey]
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys) else { return 0 }
        var total = 0
        for case let f as URL in e {
            total += (try? f.resourceValues(forKeys: Set(keys)).totalFileAllocatedSize) ?? 0
        }
        return total
    }
}

// MARK: - Components

struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 9.5, weight: .bold)).tracking(1.6)
                .foregroundStyle(Theme.text3)
                .padding(.leading, 4)
            VStack(spacing: 0) { content }
                .padding(.horizontal, 18)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x17171B), Color(hex: 0x121215)],
                                             startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                )
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
        }
    }
}

struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String?
    let control: Control

    init(_ title: String, _ subtitle: String?, @ViewBuilder control: () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Theme.text1)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Theme.text3)
                        .contentTransition(.opacity)
                }
            }
            Spacer(minLength: 8)
            control
        }
        .frame(minHeight: 52)
    }
}

struct PillToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xE6D5AE), Theme.champagne], startPoint: .top, endPoint: .bottom))
                           : AnyShapeStyle(Color.white.opacity(0.07)))
                .overlay(Capsule().strokeBorder(Theme.edge, lineWidth: 1))
            Circle()
                .fill(isOn ? AnyShapeStyle(Color(hex: 0x111113))
                           : AnyShapeStyle(LinearGradient(colors: [Theme.text1, Color(hex: 0xBDB9B0)], startPoint: .top, endPoint: .bottom)))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.black.opacity(0.35)).offset(y: 1))
                .padding(3)
        }
        .frame(width: 44, height: 26)
        .contentShape(Capsule())
        .onTapGesture {
            withAnimation(Theme.springPop) { isOn.toggle() }
            Sound.play(.filter)
        }
    }
}

struct Segmented<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { o in
                Text(label(o))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(o == selection ? Color.black : Theme.text2)
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background {
                        if o == selection {
                            Capsule().fill(Theme.text1).matchedGeometryEffect(id: "seg", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                    .onTapGesture {
                        guard o != selection else { return }
                        withAnimation(Theme.springSnappy) { selection = o }
                        Sound.play(.filter)
                    }
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
    }
}

struct LineSlider: View {
    @Binding var value: Double
    var onRelease: () -> Void = {}
    @GestureState private var dragging = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 18
            let x = CGFloat(value) * w
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08)).frame(height: 5)
                    .padding(.horizontal, 9)
                Capsule().fill(Theme.champagne).frame(width: x + 9, height: 5)
                    .padding(.leading, 9 - 4.5)
                Circle()
                    .fill(LinearGradient(colors: [Theme.text1, Color(hex: 0xBDB9B0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.black.opacity(0.45)).offset(y: 1.5))
                    .scaleEffect(dragging ? 1.15 : 1)
                    .animation(Theme.springSnappy, value: dragging)
                    .offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($dragging) { _, s, _ in s = true }
                    .onChanged { v in value = Double(min(max(0, (v.location.x - 9) / w), 1)) }
                    .onEnded { _ in onRelease() }
            )
        }
        .frame(width: 170, height: 26)
    }
}

struct CapsuleButton: View {
    let title: String
    var destructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(destructive ? Color(hex: 0xFF8A80) : Theme.text1)
                .contentTransition(.opacity)
        }
        .buttonStyle(PressableCapsule())
    }
}

struct PressableCapsule: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(
                ZStack {
                    Capsule().fill(Color.black.opacity(0.5)).offset(y: pressed ? 0.5 : 2)
                    Capsule().fill(LinearGradient(colors: [Color(hex: 0x2A2A30), Color(hex: 0x1C1C20)], startPoint: .top, endPoint: .bottom))
                }
            )
            .overlay(Capsule().strokeBorder(Theme.edge, lineWidth: 1))
            .scaleEffect(pressed ? 0.95 : 1)
            .animation(Theme.springSnappy, value: pressed)
            .contentShape(Capsule())
    }
}

struct StatusChip: View {
    let text: String
    let icon: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 9, weight: .heavy))
            Text(text).font(.system(size: 9.5, weight: .bold)).tracking(1.2)
        }
        .foregroundStyle(Theme.champagne)
        .padding(.horizontal, 11)
        .frame(height: 26)
        .background(Capsule().fill(Theme.champagne.opacity(0.1)))
        .overlay(Capsule().strokeBorder(Theme.champagne.opacity(0.3), lineWidth: 1))
        .transition(.scale(scale: 0.8).combined(with: .opacity))
    }
}

final class RecorderState: ObservableObject {
    @Published var recording = false
    @Published var hint: String?
    @Published var pulse = false
    private var monitor: Any?

    func start(prefs: Prefs) {
        HotKey.shared.unregister()
        hint = nil
        withAnimation(Theme.springSnappy) { recording = true }
        withAnimation(.easeInOut(duration: 0.7).repeatForever()) { pulse = true }
        Sound.play(.filter)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            let flags = e.modifierFlags.intersection([.command, .option, .control, .shift])
            if e.keyCode == 53 && flags.isEmpty { self.stop(prefs: prefs, save: nil); return nil }
            guard flags.contains(.command) || flags.contains(.option) || flags.contains(.control) else {
                withAnimation { self.hint = "Add ⌘, ⌥ or ⌃" }
                Sound.play(.remove)
                return nil
            }
            guard let label = KeyNames.label(code: e.keyCode, flags: flags) else { return nil }
            self.stop(prefs: prefs, save: (Int(e.keyCode), KeyNames.carbon(flags), label))
            return nil
        }
    }

    func stop(prefs: Prefs, save: (Int, Int, String)?) {
        guard recording else { return }
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        pulse = false
        if let (code, mods, label) = save {
            if HotKey.shared.register(code: code, mods: mods) {
                prefs.hotKeyCode = code
                prefs.hotKeyMods = mods
                prefs.hotKeyLabel = label
                hint = nil
                Sound.play(.pin)
            } else {
                withAnimation { hint = "Taken by another app" }
                Sound.play(.remove)
            }
        }
        // Always end with a valid registration.
        HotKey.shared.register(code: prefs.hotKeyCode, mods: prefs.hotKeyMods)
        withAnimation(Theme.springSnappy) { recording = false }
    }
}

struct HotKeyRecorder: View {
    @ObservedObject var prefs: Prefs
    @StateObject private var rec = RecorderState()

    var body: some View {
        HStack(spacing: 8) {
            if let hint = rec.hint {
                Text(hint).font(.system(size: 11, weight: .medium)).foregroundStyle(Color(hex: 0xFF8A80))
                    .transition(.opacity)
            }
            HStack(spacing: 3) {
                if rec.recording {
                    Text("Press a shortcut…")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.champagne)
                        .opacity(rec.pulse ? 0.45 : 1)
                        .padding(.horizontal, 6)
                } else {
                    ForEach(prefs.hotKeyLabel.split(separator: " ").map(String.init), id: \.self) { Keycap(label: $0) }
                }
            }
            .padding(.horizontal, 8)
            .frame(minWidth: 96, minHeight: 32)
            .background(Capsule().fill(Color.black.opacity(0.35)))
            .overlay(Capsule().strokeBorder(rec.recording ? Theme.champagne.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 1))
            .contentShape(Capsule())
            .onTapGesture { rec.recording ? rec.stop(prefs: prefs, save: nil) : rec.start(prefs: prefs) }
        }
        .onDisappear { rec.stop(prefs: prefs, save: nil) }
    }
}
