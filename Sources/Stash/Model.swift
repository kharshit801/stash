import AppKit
import Combine
import CryptoKit
import ImageIO
import QuickLookThumbnailing
import UniformTypeIdentifiers

// MARK: - Clip item

struct ClipItem: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, image, file }

    var id = UUID()
    var kind: Kind
    var snippet: String = ""          // first line, precomputed for fast list rendering
    var text: String = ""
    var filePaths: [String] = []
    var imageFile: String? = nil
    var thumbFile: String? = nil
    var imageWidth: Int = 0
    var imageHeight: Int = 0
    var byteSize: Int = 0
    var contentHash: String? = nil
    var sourceApp: String? = nil
    var sourceBundleID: String? = nil
    var date = Date()
    var pinned = false

    static func makeSnippet(_ text: String) -> String {
        let head = text.prefix(600)
        let line = head.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        return String(line.prefix(140))
    }

    func sameContent(as other: ClipItem) -> Bool {
        guard kind == other.kind else { return false }
        switch kind {
        case .text: return text == other.text
        case .file: return filePaths == other.filePaths
        case .image: return contentHash != nil && contentHash == other.contentHash
        }
    }

    func matches(_ token: Substring) -> Bool {
        let opts: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        if text.range(of: token, options: opts) != nil { return true }
        if let app = sourceApp, app.range(of: token, options: opts) != nil { return true }
        if kind == .image, "image".range(of: token, options: opts) != nil { return true }
        return filePaths.contains { $0.range(of: token, options: opts) != nil }
    }

    /// What ⌘O opens: the file(s), the stored image, or a copied link. Nil for plain text.
    var openTargets: [URL] {
        switch kind {
        case .file:
            return filePaths.map { URL(fileURLWithPath: $0) }
        case .image:
            if let path = filePaths.first { return [URL(fileURLWithPath: path)] }
            return imageFile.map { [Paths.image($0)] } ?? []
        case .text:
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.contains(where: \.isWhitespace), t.count < 4096,
                  let url = URL(string: t), let scheme = url.scheme?.lowercased(),
                  ["http", "https", "mailto"].contains(scheme) else { return [] }
            return [url]
        }
    }

    var canOpen: Bool { !openTargets.isEmpty }

    var subtitle: String {
        [sourceApp, Fmt.relative(date)].compactMap { $0 }.joined(separator: "  ·  ")
    }

    /// Only what fits on screen is laid out — long clips stay instant to preview.
    static let previewLimit = 4_000
    var previewText: String { String(text.prefix(Self.previewLimit)) }
    var isTruncated: Bool { text.count > Self.previewLimit }

    var stats: TextStats.Entry { TextStats.of(self) }

    var meta: [(String, String)] {
        var m: [(String, String)] = [("SOURCE", sourceApp ?? "Unknown"), ("COPIED", Fmt.relative(date))]
        switch kind {
        case .text:
            m.append(("CHARACTERS", Fmt.number(stats.chars)))
            m.append(("WORDS", Fmt.number(stats.words)))
        case .image:
            m.append(("DIMENSIONS", "\(imageWidth) × \(imageHeight)"))
            m.append(("SIZE", Fmt.bytes(byteSize)))
        case .file:
            if filePaths.count == 1 {
                let url = URL(fileURLWithPath: filePaths[0])
                m.append(("KIND", UTType(filenameExtension: url.pathExtension)?.localizedDescription?.capitalized ?? "File"))
                if byteSize > 0 { m.append(("SIZE", Fmt.bytes(byteSize))) }
            } else {
                m.append(("ITEMS", "\(filePaths.count)"))
            }
        }
        return m
    }
}

/// Character/word counts and code detection, computed once per item instead of on every render.
enum TextStats {
    struct Entry { let chars: Int; let words: Int; let code: Bool }
    private static var cache: [UUID: Entry] = [:]

    static func of(_ item: ClipItem) -> Entry {
        if let e = cache[item.id] { return e }
        var words = 0
        item.text.enumerateSubstrings(in: item.text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in words += 1 }
        let sample = item.text.prefix(2_000)
        let markers = ["{", "};", "=>", "func ", "def ", "</", "const ", "import ", "return ", "#include"]
        let code = sample.contains("\n") && markers.filter { sample.contains($0) }.count >= 2
        let e = Entry(chars: item.text.count, words: words, code: code)
        if cache.count > 400 { cache.removeAll() }
        cache[item.id] = e
        return e
    }
}

enum FileIcons {
    private static var cache: [String: NSImage] = [:]
    static func icon(_ path: String) -> NSImage {
        if let i = cache[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        if cache.count > 200 { cache.removeAll() }
        cache[path] = i
        return i
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

// MARK: - Storage

enum Paths {
    static let root: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Stash", isDirectory: true)
        try? FileManager.default.createDirectory(at: base.appendingPathComponent("images"), withIntermediateDirectories: true)
        return base
    }()
    static var db: URL { root.appendingPathComponent("history.json") }
    static func image(_ name: String) -> URL { root.appendingPathComponent("images").appendingPathComponent(name) }
}

final class HistoryStore: ObservableObject {
    @Published private(set) var items: [ClipItem] = []
    /// Max unpinned items kept. Older ones are dropped (and their files deleted).
    var limit: Int { Prefs.shared.historyLimit }

    private let io = DispatchQueue(label: "app.stash.io", qos: .utility)
    private var pendingSave: DispatchWorkItem?

    init() {
        if let data = try? Data(contentsOf: Paths.db),
           let decoded = try? JSONDecoder().decode([ClipItem].self, from: data) {
            items = decoded
        }
    }

    func add(_ item: ClipItem) {
        var list = items
        if let i = list.firstIndex(where: { $0.sameContent(as: item) }) {
            var existing = list.remove(at: i)
            existing.date = item.date
            existing.sourceApp = item.sourceApp ?? existing.sourceApp
            existing.sourceBundleID = item.sourceBundleID ?? existing.sourceBundleID
            list.insert(existing, at: 0)
        } else {
            list.insert(item, at: 0)
        }
        commit(list)
    }

    /// Upgrades image files saved by older versions (stored as plain files) into image items.
    func upgradeImageFiles() {
        let candidates = items.filter {
            $0.kind == .file && $0.filePaths.count == 1 && ImageProcessor.isImageFile(URL(fileURLWithPath: $0.filePaths[0]))
        }
        guard !candidates.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var upgraded: [UUID: ClipItem] = [:]
            for old in candidates {
                guard var new = ImageProcessor.ingest(fileURL: URL(fileURLWithPath: old.filePaths[0])) else { continue }
                new.id = old.id
                new.date = old.date
                new.pinned = old.pinned
                new.sourceApp = old.sourceApp
                new.sourceBundleID = old.sourceBundleID
                upgraded[old.id] = new
            }
            DispatchQueue.main.async {
                guard let self, !upgraded.isEmpty else { return }
                self.commit(self.items.map { upgraded[$0.id] ?? $0 })
            }
        }
    }

    /// Attach a Quick Look thumbnail that finished rendering after the item was added.
    func setThumbnail(_ name: String, size: Int, for id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else {
            io.async { try? FileManager.default.removeItem(at: Paths.image(name)) }
            return
        }
        var list = items
        list[i].thumbFile = name
        if size > 0 { list[i].byteSize = size }
        commit(list)
    }

    /// Single files saved before previews existed (or whose preview failed) get one now.
    func backfillFileThumbnails() {
        for item in items where item.kind == .file && item.filePaths.count == 1 && item.thumbFile == nil {
            FileThumbnails.make(for: URL(fileURLWithPath: item.filePaths[0])) { [weak self] name, size in
                guard let name else { return }
                self?.setThumbnail(name, size: size, for: item.id)
            }
        }
    }

    func imageID(hash: String) -> UUID? {
        items.first { $0.kind == .image && $0.contentHash == hash }?.id
    }

    func bump(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var list = items
        var it = list.remove(at: i)
        it.date = Date()
        list.insert(it, at: 0)
        commit(list)
    }

    func togglePin(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var list = items
        list[i].pinned.toggle()
        commit(list)
    }

    func delete(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var list = items
        removeFiles(of: list.remove(at: i))
        commit(list)
    }

    func clearUnpinned() {
        items.filter { !$0.pinned }.forEach(removeFiles)
        commit(items.filter(\.pinned))
    }

    func applyLimit() { commit(items) }

    private func commit(_ list: [ClipItem]) {
        var unpinned = 0
        var kept: [ClipItem] = []
        kept.reserveCapacity(list.count)
        for it in list {
            if it.pinned { kept.append(it); continue }
            if unpinned < limit { kept.append(it); unpinned += 1 } else { removeFiles(of: it) }
        }
        items = kept
        save()
    }

    private func removeFiles(of item: ClipItem) {
        let names = [item.imageFile, item.thumbFile].compactMap { $0 }
        guard !names.isEmpty else { return }
        names.forEach { ImageCache.shared.evict($0) }
        io.async { names.forEach { try? FileManager.default.removeItem(at: Paths.image($0)) } }
    }

    private func save() {
        pendingSave?.cancel()
        let snapshot = items
        let work = DispatchWorkItem {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: Paths.db, options: .atomic)
            }
        }
        pendingSave = work
        io.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
}

// MARK: - Images

final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, NSImage>()
    private init() { cache.countLimit = 60 }

    func thumb(_ item: ClipItem) -> NSImage? {
        guard let name = item.thumbFile else { return nil }
        if let img = cache.object(forKey: name as NSString) { return img }
        guard let img = NSImage(contentsOf: Paths.image(name)) else { return nil }
        cache.setObject(img, forKey: name as NSString)
        return img
    }

    func evict(_ name: String) { cache.removeObject(forKey: name as NSString) }
}

enum ImageProcessor {
    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Writes the full image + a small thumbnail to disk. Only the thumbnail is ever loaded into memory for display.
    static func ingest(data: Data, hash: String) -> ClipItem? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        let h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 720,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }

        let id = UUID()
        let full = "\(id.uuidString).png"
        let small = "\(id.uuidString)-thumb.png"
        if (CGImageSourceGetType(src) as String?) == UTType.png.identifier {
            guard (try? data.write(to: Paths.image(full))) != nil else { return nil }
        } else {
            guard let cg = CGImageSourceCreateImageAtIndex(src, 0, nil), writePNG(cg, to: Paths.image(full)) else { return nil }
        }
        guard writePNG(thumb, to: Paths.image(small)) else { return nil }
        let attrs = try? FileManager.default.attributesOfItem(atPath: Paths.image(full).path)
        let size = (attrs?[.size] as? Int) ?? data.count

        return ClipItem(id: id, kind: .image, snippet: "Image  \(w) × \(h)",
                        imageFile: full, thumbFile: small, imageWidth: w, imageHeight: h,
                        byteSize: size, contentHash: hash)
    }

    static func fileKey(_ url: URL) -> String { "file:" + url.standardizedFileURL.path }

    static func isImageFile(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }

    /// Image file copied in Finder: keep a reference to the original (no duplicate on disk) + a thumbnail.
    static func ingest(fileURL url: URL) -> ClipItem? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 720,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let id = UUID()
        let small = "\(id.uuidString)-thumb.png"
        guard writePNG(thumb, to: Paths.image(small)) else { return nil }
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return ClipItem(id: id, kind: .image, snippet: url.lastPathComponent, text: url.lastPathComponent,
                        filePaths: [url.path], thumbFile: small,
                        imageWidth: props[kCGImagePropertyPixelWidth] as? Int ?? 0,
                        imageHeight: props[kCGImagePropertyPixelHeight] as? Int ?? 0,
                        byteSize: (attrs?[.size] as? Int) ?? 0, contentHash: fileKey(url))
    }

    static func writePNG(_ img: CGImage, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, img, nil)
        return CGImageDestinationFinalize(dest)
    }
}

/// Quick Look previews for files (PDF pages, documents, videos…), rendered once at capture and
/// stored next to image thumbnails. Files with no visual preview get nil and keep their icon.
enum FileThumbnails {
    static func make(for url: URL, completion: @escaping (_ name: String?, _ size: Int) -> Void) {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int ?? 0
        guard FileManager.default.fileExists(atPath: url.path) else { completion(nil, 0); return }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 360, height: 360),
                                                   scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
            var name: String?
            if let cg = rep?.cgImage {
                let n = "\(UUID().uuidString)-thumb.png"
                if ImageProcessor.writePNG(cg, to: Paths.image(n)) { name = n }
            }
            DispatchQueue.main.async { completion(name, size) }
        }
    }
}

enum AppIcons {
    private static var cache: [String: NSImage] = [:]
    static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let c = cache[bundleID] { return c }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 40, height: 40)
        cache[bundleID] = icon
        return icon
    }
}

// MARK: - Formatting

enum Fmt {
    static func relative(_ date: Date) -> String {
        let s = Date().timeIntervalSince(date)
        if s < 45 { return "Just now" }
        if s < 3600 { return "\(Int(s / 60))m ago" }
        if s < 86_400 { return "\(Int(s / 3600))h ago" }
        if s < 7 * 86_400 { return "\(Int(s / 86_400))d ago" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    static func bucket(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        if Date().timeIntervalSince(date) < 7 * 86_400 { return "This week" }
        return "Earlier"
    }

    static func number(_ n: Int) -> String { n.formatted(.number) }
    static func bytes(_ n: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file) }
}
