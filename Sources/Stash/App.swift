import AppKit
import Carbon
import ServiceManagement
import SwiftUI

// MARK: - HUD toast

final class HUDModel: ObservableObject {
    @Published var title = ""
    @Published var detail: String?
    @Published var icon = "checkmark"
    @Published var visible = false
}

struct HUDView: View {
    @ObservedObject var model: HUDModel
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: model.icon)
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(.black)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.champagne))
            VStack(alignment: .leading, spacing: 1) {
                Text(model.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text1)
                if let d = model.detail {
                    Text(d).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text2)
                }
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 18)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color(hex: 0x111113)).shadow(color: .black.opacity(0.5), radius: 18, y: 10))
        .overlay(Capsule().strokeBorder(Theme.edge, lineWidth: 1))
        // Translate + fade only: moving a layer is free, scaling a shadowed one re-renders the blur each frame.
        .opacity(model.visible ? 1 : 0)
        .offset(y: model.visible ? 0 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

final class HUD {
    static let shared = HUD()
    private let panel: NSPanel
    private let model = HUDModel()
    private var hideWork: DispatchWorkItem?
    private let size = NSSize(width: 520, height: 120)

    private init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: HUDView(model: model))
        host.sizingOptions = []
        panel.contentView = host
    }

    func show(_ title: String, detail: String? = nil, icon: String = "checkmark") {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let vf = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: vf.midX - size.width / 2, y: vf.minY + 60))
        }
        model.title = title
        model.detail = detail
        model.icon = icon
        if !panel.isVisible {
            model.visible = false
            panel.orderFrontRegardless()
        }
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.7)) { self.model.visible = true }
        }
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(.easeIn(duration: 0.18)) { self.model.visible = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if !self.model.visible { self.panel.orderOut(nil) }
            }
        }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + (detail == nil ? 1.3 : 2.4), execute: w)
    }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let store = HistoryStore()
    lazy var monitor = ClipboardMonitor(store: store)
    var panel: PanelController!
    var statusItem: NSStatusItem!
    lazy var settings = SettingsController(store: store)
    private var askedForAccessibility = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = PanelController(store: store)
        panel.model.onActivate = { [weak self] item, paste in self?.use(item, paste: paste) }
        panel.model.onOpenSettings = { [weak self] in self?.openSettings() }
        panel.model.onOpen = { [weak self] item in self?.open(item) }

        store.upgradeImageFiles()
        store.backfillFileThumbnails()
        monitor.paused = UserDefaults.standard.bool(forKey: "paused")
        monitor.start()

        HotKey.shared.handler = { [weak self] in self?.panel.toggle() }
        let prefs = Prefs.shared
        if !HotKey.shared.register(code: prefs.hotKeyCode, mods: prefs.hotKeyMods) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                HUD.shared.show("Shortcut \(prefs.hotKeyDisplay) is taken", detail: "Pick another one in Settings", icon: "exclamationmark")
            }
        }
        setupStatusItem()

        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.openSettings() }
        } else if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.panel.show() }
        } else if !UserDefaults.standard.bool(forKey: "onboarded") {
            UserDefaults.standard.set(true, forKey: "onboarded")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                HUD.shared.show("Stash is running", detail: "Press \(Prefs.shared.hotKeyDisplay) anytime to open your clipboard", icon: "sparkles")
                Sound.play(.paste)
            }
        }
    }

    /// Clicking Stash in the Dock or Finder while it's running opens the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.show()
        return false
    }

    private func use(_ item: ClipItem, paste: Bool) {
        monitor.ignoreChangeCount = Paster.write(item)
        panel.hide(animated: false)
        Sound.play(.paste)
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)

        let paste = paste && Prefs.shared.pasteDirectly
        if paste && Paster.canAutoPaste {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { Paster.sendPaste() }
        } else if paste {
            HUD.shared.show("Copied — press ⌘V", detail: "Allow Accessibility in System Settings for one-key paste")
            if !askedForAccessibility {
                askedForAccessibility = true
                Paster.requestAccessibility()
            }
        } else {
            HUD.shared.show("Copied to clipboard")
        }
        // Move the used item to the top once the panel is gone.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            if !item.pinned { self?.store.bump(item.id) }
        }
    }

    private func open(_ item: ClipItem) {
        let targets = item.openTargets
        let missing = targets.filter { $0.isFileURL && !FileManager.default.fileExists(atPath: $0.path) }
        guard missing.isEmpty else {
            Sound.play(.remove)
            HUD.shared.show("Can't open — file moved or deleted", detail: missing.first?.lastPathComponent, icon: "questionmark")
            return
        }
        panel.hide(animated: false)
        Sound.play(.open)
        targets.forEach { NSWorkspace.shared.open($0) }
    }

    // MARK: Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = StashMark.templateImage(size: 18)
            button.appearsDisabled = monitor.paused
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(item("Open Stash        \(Prefs.shared.hotKeyDisplay)", #selector(openPanel)))
        menu.addItem(.separator())
        menu.addItem(item(monitor.paused ? "Resume Capturing" : "Pause Capturing", #selector(togglePause)))
        let sounds = item("Sounds", #selector(toggleSounds))
        sounds.state = Prefs.shared.soundsEnabled ? .on : .off
        menu.addItem(sounds)
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(item("Clear History…", #selector(clearHistory)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Stash", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func openPanel() {
        DispatchQueue.main.async { self.panel.show() }
    }

    @objc private func togglePause() {
        monitor.paused.toggle()
        UserDefaults.standard.set(monitor.paused, forKey: "paused")
        statusItem.button?.appearsDisabled = monitor.paused
        HUD.shared.show(monitor.paused ? "Capturing paused" : "Capturing resumed",
                        icon: monitor.paused ? "pause.fill" : "play.fill")
    }

    @objc private func toggleSounds() {
        Prefs.shared.soundsEnabled.toggle()
        if Prefs.shared.soundsEnabled { Sound.play(.pin) }
    }

    @objc private func openSettings() {
        panel.hide(animated: false)
        settings.show()
    }

    @objc private func clearHistory() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Clear clipboard history?"
        alert.informativeText = "All items except pinned ones will be removed. This can't be undone."
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        if alert.runModal() == .alertFirstButtonReturn {
            store.clearUnpinned()
            Sound.play(.remove)
            HUD.shared.show("History cleared", icon: "trash.fill")
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
