import AppKit
import Combine
import SwiftUI

// MARK: - View model

final class PanelModel: ObservableObject {
    enum Filter: CaseIterable {
        case all, text, images, files, pinned
        var label: String {
            switch self {
            case .all: "ALL"
            case .text: "TEXT"
            case .images: "IMAGES"
            case .files: "FILES"
            case .pinned: "PINNED"
            }
        }
        func accepts(_ item: ClipItem) -> Bool {
            switch self {
            case .all: true
            case .text: item.kind == .text
            case .images: item.kind == .image
            case .files: item.kind == .file
            case .pinned: item.pinned
            }
        }
    }

    struct Row: Identifiable { let index: Int; let item: ClipItem; var id: UUID { item.id } }
    /// Flat list of section labels + rows. Because a row keeps the same identity wherever it lands,
    /// pinning slides it into the Pinned section instead of fading out here and in there.
    struct Entry: Identifiable {
        enum Kind { case label(String), row(Row) }
        let id: String
        let kind: Kind
    }

    let store: HistoryStore
    @Published var query = "" {
        didSet { if query != oldValue { recompute(keepSelection: false) } }
    }
    @Published private(set) var filter: Filter = .all
    @Published var selection = 0
    @Published private(set) var results: [ClipItem] = []
    @Published private(set) var entries: [Entry] = []
    /// Animation the next auto-scroll should use, so a reorder scrolls with the same spring as the rows.
    /// Expires quickly: if the reorder didn't change the selection, it must not leak into later scrolls.
    private var revealOverride: (animation: Animation, until: Date)?
    var revealAnimation: Animation? {
        get { revealOverride.flatMap { $0.until > Date() ? $0.animation : nil } }
        set { revealOverride = newValue.map { ($0, Date().addingTimeInterval(0.15)) } }
    }
    /// Precomputed y-position of every row: `top` of the row, `reveal` = where to scroll to show it
    /// (includes the section label for the first row of a section).
    private(set) var rowTops: [(top: CGFloat, reveal: CGFloat)] = []
    private(set) var contentHeight: CGFloat = 0
    @Published var visible = false
    @Published var focusToken = 0

    var onActivate: ((ClipItem, _ paste: Bool) -> Void)?
    var onOpenSettings: (() -> Void)?
    let scroller = ListScroller()
    private var cancellable: AnyCancellable?

    init(store: HistoryStore) {
        self.store = store
        recompute(from: store.items, keepSelection: false)
        // Synchronous so store mutations wrapped in withAnimation animate the list too.
        cancellable = store.$items.dropFirst().sink { [weak self] items in
            self?.recompute(from: items, keepSelection: true)
        }
    }

    var selected: ClipItem? { results[safe: selection] }

    func prepareForShow() {
        filter = .all
        query = ""
        recompute(keepSelection: false)
        selection = 0
    }

    func recompute(from items: [ClipItem]? = nil, keepSelection: Bool) {
        let source = items ?? store.items
        let keepID = keepSelection ? selected?.id : nil
        let tokens = query.split(separator: " ")
        let list = source.filter { item in
            filter.accepts(item) && tokens.allSatisfy { item.matches($0) }
        }
        let ordered = list.filter(\.pinned) + list.filter { !$0.pinned }
        results = ordered

        var entryList: [Entry] = []
        entryList.reserveCapacity(ordered.count + 4)
        var title: String?
        var tops: [(top: CGFloat, reveal: CGFloat)] = []
        tops.reserveCapacity(ordered.count)
        var y: CGFloat = 0
        for (i, item) in ordered.enumerated() {
            let t = item.pinned ? "Pinned" : Fmt.bucket(item.date)
            var reveal = y
            if t != title {
                title = t
                entryList.append(Entry(id: "section:" + t, kind: .label(t)))
                reveal = y
                y += ListMetrics.label
            }
            tops.append((top: y, reveal: reveal))
            y += ListMetrics.rowSlot
            entryList.append(Entry(id: item.id.uuidString, kind: .row(Row(index: i, item: item))))
        }
        rowTops = tops
        contentHeight = y + ListMetrics.bottomPad
        entries = entryList

        if let keepID, let i = ordered.firstIndex(where: { $0.id == keepID }) {
            selection = i
        } else if !keepSelection {
            selection = 0
        } else {
            selection = min(selection, max(0, ordered.count - 1))
        }
    }

    // MARK: Intents

    func move(_ delta: Int) {
        guard !results.isEmpty else { return }
        let next = max(0, min(results.count - 1, selection + delta))
        guard next != selection else { return }
        withAnimation(Theme.springNav) { selection = next }
        Sound.play(.tick)
    }

    func select(_ index: Int) {
        guard index != selection else { return }
        withAnimation(Theme.springNav) { selection = index }
        Sound.play(.tick)
    }

    func setFilter(_ f: Filter) {
        guard f != filter else { return }
        withAnimation(Theme.springSnappy) {
            filter = f
            recompute(keepSelection: false)
        }
        Sound.play(.filter)
    }

    func cycleFilter(_ delta: Int) {
        let all = Filter.allCases
        let i = all.firstIndex(of: filter)!
        setFilter(all[(i + delta + all.count) % all.count])
    }

    func activate(paste: Bool) {
        guard let item = selected else { return }
        onActivate?(item, paste)
    }

    var onOpen: ((ClipItem) -> Void)?

    func openSelected() {
        guard let item = selected else { return }
        guard item.canOpen else { Sound.play(.remove); return }
        onOpen?(item)
    }

    func activate(index: Int) {
        guard results.indices.contains(index) else { return }
        selection = index
        activate(paste: true)
    }

    func togglePin() {
        guard let item = selected else { return }
        revealAnimation = Theme.springMove
        withAnimation(Theme.springMove) { store.togglePin(item.id) }
        Sound.play(.pin)
    }

    func deleteSelected() {
        guard let item = selected else { return }
        revealAnimation = Theme.springMove
        withAnimation(Theme.springMove) { store.delete(item.id) }
        Sound.play(.remove)
    }
}

// MARK: - Window

final class StashPanel: NSPanel {
    var onResignKey: (() -> Void)?

    init(size: CGSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }
}

final class PanelController {
    let model: PanelModel
    private let panel: StashPanel
    private var keyMonitor: Any?
    private(set) var shown = false

    init(store: HistoryStore) {
        model = PanelModel(store: store)
        panel = StashPanel(size: Layout.windowSize)
        let host = NSHostingView(rootView: PanelView(model: model))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: Layout.windowSize)
        panel.contentView = host
        panel.onResignKey = { [weak self] in self?.hide() }
    }

    func toggle() { shown ? hide() : show() }

    func show() {
        guard !shown else { return }
        shown = true
        model.visible = false
        model.prepareForShow()
        position()
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
        Sound.play(.open)
        DispatchQueue.main.async {
            withAnimation(Theme.springPop) { self.model.visible = true }
            self.model.focusToken += 1
        }
    }

    /// Animated close for esc / click-away. When pasting we close instantly so ⌘V lands in the right app.
    func hide(animated: Bool = true) {
        guard shown else { return }
        shown = false
        removeKeyMonitor()
        if animated {
            Sound.play(.close)
            withAnimation(.easeIn(duration: 0.12)) { model.visible = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { [weak self] in
                guard let self, !self.shown else { return }
                self.panel.orderOut(nil)
            }
        } else {
            model.visible = false
            panel.orderOut(nil)
        }
    }

    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        let size = Layout.windowSize
        let x = vf.midX - size.width / 2
        let y = max(vf.minY, vf.maxY - vf.height * 0.16 - size.height)
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: false)
    }

    private static let digitKeys: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25] // 1…9

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.shown else { return e }
            let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let cmd = mods.contains(.command)
            switch e.keyCode {
            case 125: self.model.move(1); return nil                       // ↓
            case 126: self.model.move(-1); return nil                      // ↑
            case 36, 76: self.model.activate(paste: true); return nil      // ↩
            case 53:                                                       // esc
                if !self.model.query.isEmpty { self.model.query = "" } else { self.hide() }
                return nil
            case 48: self.model.cycleFilter(mods.contains(.shift) ? -1 : 1); return nil // ⇥
            case 51 where cmd: self.model.deleteSelected(); return nil     // ⌘⌫
            case 35 where cmd: self.model.togglePin(); return nil          // ⌘P
            case 8 where cmd && !mods.contains(.shift): self.model.activate(paste: false); return nil // ⌘C
            case 43 where cmd: self.model.onOpenSettings?(); return nil    // ⌘,
            case 31 where cmd: self.model.openSelected(); return nil       // ⌘O
            default:
                if cmd, let i = Self.digitKeys.firstIndex(of: e.keyCode) {
                    self.model.activate(index: i)
                    return nil
                }
                return e
            }
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil
    }
}
