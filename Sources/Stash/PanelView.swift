import AppKit
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PanelModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        ZStack {
            // The big soft shadow sits on its own static layer that only FADES — it is never scaled
            // or moved, so it is rasterised once instead of on every animation frame.
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.black)
                .shadow(color: .black.opacity(0.55), radius: 34, x: 0, y: 22)
                .frame(width: Layout.width, height: Layout.height)
                .opacity(model.visible ? 1 : 0)
            content
                .scaleEffect(model.visible ? 1 : 0.97, anchor: .top)
                .opacity(model.visible ? 1 : 0)
                .offset(y: model.visible ? 0 : -8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .onAppear { searchFocused = true }
        .onChange(of: model.focusToken) { searchFocused = true }
    }

    private var content: some View {
        VStack(spacing: 0) {
            header
            Hairline()
            HStack(spacing: 0) {
                ClipList(model: model, scroller: model.scroller).frame(width: 322)
                Hairline(vertical: true)
                // Preview swaps instantly (no cross-fade): re-laying out text every frame was a big source of jank.
                PreviewPane(item: model.selected) { model.openSelected() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transaction { $0.animation = nil }
            }
            Hairline()
            footer
        }
        .frame(width: Layout.width, height: Layout.height)
        .background(PanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.text3)
            TextField("", text: $model.query, prompt: Text("Search your stash").foregroundColor(Theme.text3))
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Theme.text1)
                .tint(Theme.champagne)
                .focused($searchFocused)
            FilterChips(selection: model.filter) { model.setFilter($0) }
        }
        .padding(.horizontal, 22)
        .frame(height: 62)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 13) {
            HStack(spacing: 0) {
                Text("stash").font(.system(size: 14, weight: .heavy)).tracking(-0.4).foregroundStyle(Theme.text1)
                Text(".").font(.system(size: 14, weight: .heavy)).foregroundStyle(Theme.champagne)
            }
            Button { model.onOpenSettings?() } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.text3)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings  ⌘,")
            Text("\(model.store.items.count) items")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.text3)
                .contentTransition(.numericText())
            Spacer()
            KeyHint(keys: ["↩"], label: "Paste")
            // Always present, only dimmed when not openable — so the footer never re-flows.
            KeyHint(keys: ["⌘", "O"], label: "Open")
                .opacity(model.selected?.canOpen == true ? 1 : 0.35)
                .animation(.easeOut(duration: 0.15), value: model.selected?.canOpen == true)
            KeyHint(keys: ["⌘", "P"], label: model.selected?.pinned == true ? "Unpin" : "Pin", reserve: ["Pin", "Unpin"])
            KeyHint(keys: ["⌘", "⌫"], label: "Delete")
            KeyHint(keys: ["⇥"], label: "Filter")
            KeyHint(keys: ["esc"], label: "Close")
        }
        .padding(.horizontal, 18)
        .frame(height: 42)
    }
}

// MARK: - List

/// Scroll state. `position` is published (it drives programmatic scrolling); offset/height are
/// plain properties updated on every scroll frame without causing a re-render.
final class ListScroller: ObservableObject {
    @Published var position = ScrollPosition(idType: UUID.self)
    var offset: CGFloat = 0
    var height: CGFloat = 0
}

struct ScrollMetrics: Equatable { var offset: CGFloat; var height: CGFloat }

struct ClipList: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var scroller: ListScroller

    // MARK: List

    @ViewBuilder var body: some View {
        if model.results.isEmpty {
            EmptyState(hasAny: !model.store.items.isEmpty, query: model.query, filter: model.filter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.entries) { entry in
                        switch entry.kind {
                        case .label(let title):
                            SectionLabel(text: title)
                                .transition(.opacity)
                        case .row(let row):
                            ClipRow(item: row.item, index: row.index, selected: row.index == model.selection)
                                .frame(height: ListMetrics.rowHeight)
                                .frame(height: ListMetrics.rowSlot)
                                .onTapGesture(count: 2) { model.activate(index: row.index) }
                                .onTapGesture { model.select(row.index) }
                                .transition(.opacity)
                        }
                    }
                }
                // One highlight card, positioned from precomputed geometry. It lives inside the
                // scroll content, so it moves in lockstep with scrolling — no matched-geometry hand-off.
                .background(alignment: .topLeading) {
                    if let t = model.rowTops[safe: model.selection] {
                        SelectionCard()
                            .frame(height: ListMetrics.rowHeight)
                            .offset(y: t.top + (ListMetrics.rowSlot - ListMetrics.rowHeight) / 2)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, ListMetrics.bottomPad)
            }
            .scrollPosition($scroller.position)
            .onScrollGeometryChange(for: ScrollMetrics.self) { g in
                ScrollMetrics(offset: g.contentOffset.y, height: g.containerSize.height)
            } action: { _, m in
                scroller.offset = m.offset   // plain stored props: no re-render per scroll frame
                scroller.height = m.height
            }
            .onChange(of: model.selection) { _, i in reveal(i) }
            .onChange(of: model.query) { scroller.position.scrollTo(y: 0) }
            .onChange(of: model.filter) { scroller.position.scrollTo(y: 0) }
            .onChange(of: model.focusToken) { scroller.position.scrollTo(y: 0) }
        }
    }

    /// Scrolls only when the selected row would leave the viewport, using the same spring as the highlight.
    private func reveal(_ index: Int) {
        // Consume the one-shot animation up front so it never leaks into later arrow-key scrolls.
        let animation = model.revealAnimation ?? Theme.springNav
        model.revealAnimation = nil
        guard let t = model.rowTops[safe: index], scroller.height > 0 else { return }
        let pad: CGFloat = 8
        let top = scroller.offset, bottom = scroller.offset + scroller.height
        var target: CGFloat?
        if t.reveal < top + pad {
            target = index == 0 ? 0 : t.reveal - pad
        } else if t.top + ListMetrics.rowSlot > bottom - pad {
            target = t.top + ListMetrics.rowSlot - scroller.height + pad
        }
        guard var y = target else { return }
        y = min(max(0, y), max(0, model.contentHeight - scroller.height))
        scroller.offset = y
        withAnimation(animation) { scroller.position.scrollTo(y: y) }
    }

}

// MARK: - Pieces

struct PanelBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [.white.opacity(0.055), .clear], center: .topLeading, startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Theme.champagne.opacity(0.035), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 420)
        }
    }
}

struct FilterChips: View {
    let selection: PanelModel.Filter
    let onSelect: (PanelModel.Filter) -> Void
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PanelModel.Filter.allCases, id: \.self) { f in
                Text(f.label)
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(f == selection ? Color.black : Theme.text2)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background {
                        if f == selection {
                            Capsule().fill(Theme.text1)
                                .matchedGeometryEffect(id: "chip", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                    .onTapGesture { onSelect(f) }
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
    }
}

struct ClipRow: View {
    let item: ClipItem
    let index: Int
    let selected: Bool

    var body: some View {
        HStack(spacing: 11) {
            RowIcon(item: item, selected: selected)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.snippet.isEmpty ? " " : item.snippet)
                    .font(.system(size: 13, weight: .medium)) // constant weight: changing it re-flows text = jitter
                    .foregroundStyle(selected ? Theme.text1 : Theme.text1.opacity(0.76))
                    .lineLimit(1)
                Text(item.subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.text3)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(40))
                    .foregroundStyle(Theme.champagne)
            }
            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(selected ? Theme.text2 : Theme.text3.opacity(0.6))
            }
        }
        .padding(.horizontal, 10)
        .contentShape(Rectangle())
    }
}

/// The moving highlight. It animates on every ↑/↓, so it uses NO blurred shadows:
/// depth comes from a solid offset "drop" layer + gradient + edge light, all cheap to move.
struct SelectionCard: View {
    private static let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    var body: some View {
        ZStack(alignment: .leading) {
            Self.shape.fill(Color.black.opacity(0.45)).offset(y: 3)
            Self.shape.fill(LinearGradient(colors: [Color(hex: 0x27272C), Color(hex: 0x1B1B1F)],
                                           startPoint: .top, endPoint: .bottom))
            Self.shape.strokeBorder(Theme.edge, lineWidth: 1)
            Capsule().fill(Theme.champagne).frame(width: 3, height: 18).offset(x: -1)
        }
    }
}

/// Icons are monochrome until selected — keeps the list calm, the selection alive.
struct RowIcon: View {
    let item: ClipItem
    let selected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.045))
            content
                .saturation(selected ? 1 : 0)
                .opacity(selected ? 1 : 0.7)
        }
        .frame(width: 30, height: 30)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .image:
            if let img = ImageCache.shared.thumb(item) {
                Image(nsImage: img).resizable().scaledToFill()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                symbol("photo")
            }
        case .file:
            if let thumb = ImageCache.shared.thumb(item) {
                Image(nsImage: thumb).resizable().scaledToFill()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                Image(nsImage: FileIcons.icon(item.filePaths.first ?? "/"))
                    .resizable().frame(width: 22, height: 22)
            }
        case .text:
            if let icon = AppIcons.icon(for: item.sourceBundleID) {
                Image(nsImage: icon).resizable().frame(width: 20, height: 20)
            } else {
                symbol("text.alignleft")
            }
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text2)
    }
}

struct PreviewPane: View {
    let item: ClipItem?
    var onOpen: () -> Void = {}

    var body: some View {
        ZStack {
            if let item {
                VStack(spacing: 0) {
                    content(item).frame(maxWidth: .infinity, maxHeight: .infinity)
                    Hairline()
                    HStack(alignment: .top, spacing: 26) {
                        ForEach(item.meta, id: \.0) { label, value in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(label).font(.system(size: 9, weight: .bold)).tracking(1.4).foregroundStyle(Theme.text3)
                                Text(value).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.text1).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 22)
                    .frame(height: 66)
                }
            }
        }
    }

    @ViewBuilder private func content(_ item: ClipItem) -> some View {
        switch item.kind {
        case .text:
            let code = item.stats.code
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(item.previewText)
                        .font(code ? .system(size: 12, design: .monospaced) : .system(size: 14))
                        .lineSpacing(code ? 3 : 5)
                        .foregroundStyle(Theme.text1.opacity(0.9))
                        .textSelection(.enabled)
                    if item.isTruncated {
                        Text("+ \(Fmt.number(item.stats.chars - ClipItem.previewLimit)) more characters — paste to get all of it")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.text3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(22)
            }
            .id(item.id) // fresh scroll offset per item
        case .image:
            if let img = ImageCache.shared.thumb(item) {
                Image(nsImage: img).resizable().scaledToFit()
                    .onTapGesture(perform: onOpen)
                    .help("Click or press ⌘O to open")
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
                    .padding(28)
            } else {
                Text("Image unavailable").foregroundStyle(Theme.text3)
            }
        case .file where item.filePaths.count == 1 && ImageCache.shared.thumb(item) != nil:
            // Single file with a Quick Look preview: show the page/frame like an image, name underneath.
            let path = item.filePaths[0]
            VStack(spacing: 14) {
                Image(nsImage: ImageCache.shared.thumb(item)!).resizable().scaledToFit()
                    .onTapGesture(perform: onOpen)
                    .help("Click or press ⌘O to open")
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
                    .frame(maxHeight: .infinity)
                HStack(spacing: 8) {
                    Image(nsImage: FileIcons.icon(path)).resizable().frame(width: 16, height: 16)
                    Text((path as NSString).lastPathComponent)
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Theme.text1)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
        case .file:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(item.filePaths, id: \.self) { path in
                        HStack(spacing: 12) {
                            Image(nsImage: FileIcons.icon(path)).resizable().frame(width: 34, height: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text((path as NSString).lastPathComponent)
                                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text1)
                                Text(path).font(.system(size: 11)).foregroundStyle(Theme.text3)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
        }
    }
}

struct EmptyState: View {
    let hasAny: Bool
    let query: String
    let filter: PanelModel.Filter

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: 0x222226), Color(hex: 0x111113)], startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Theme.edge, lineWidth: 1))
                    .shadow(color: .black.opacity(0.6), radius: 12, y: 8)
                Image(systemName: hasAny ? "magnifyingglass" : "square.stack")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.champagne)
            }
            .frame(width: 54, height: 54)
            VStack(spacing: 5) {
                Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.text1)
                Text(subtitle).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text3)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
    }

    private var title: String {
        if !hasAny { return "Nothing stashed yet." }
        if !query.isEmpty { return "No matches." }
        return "Empty here."
    }

    private var subtitle: String {
        if !hasAny { return "Copy anything.\nIt lands here." }
        if !query.isEmpty { return "Nothing for “\(query)”." }
        return "No \(filter.label.lowercased()) items yet."
    }
}

/// Footer hint. Two rules keep it rock-steady:
/// 1. The label box is as wide as its widest variant ("Unpin"), so swapping Pin⇄Unpin never moves
///    anything — the words just cross-fade in place.
/// 2. Keycaps are flattened into one layer, so glyph and keycap can never drift apart.
struct KeyHint: View {
    let keys: [String]
    let label: String
    var reserve: [String] = []

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 2) { ForEach(keys, id: \.self) { Keycap(label: $0) } }
                .padding(.bottom, 2) // room for the keycap's drop layer inside the flattened layer
                .drawingGroup()
                .padding(.bottom, -2)
            ZStack(alignment: .leading) {
                ForEach(reserve.isEmpty ? [label] : reserve, id: \.self) { word in
                    Text(word)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                        .fixedSize()   // never wrap or squeeze a hint label
                        .opacity(word == label ? 1 : 0)
                }
            }
            .animation(.easeOut(duration: 0.18), value: label)
        }
    }
}
