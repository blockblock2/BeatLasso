// BeatLasso — type an NCS song name, press Enter, and the MP3 lands in your Downloads folder.
//
// Searches ncs.io (NoCopyrightSounds) and uses the same free download link as the
// site's own Download button. One Swift file using only what's built into macOS,
// so it runs with BananaPeel without installing anything.

import AppKit
import SwiftUI
import Combine
import AVFoundation

let UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

struct Track: Identifiable {
    let id: String        // the part after /api/download/, e.g. "FeelingsFade"
    let title: String
    let artists: String
    var downloadURL: URL { URL(string: "https://ncs.io/api/download/\(id)")! }
    var pageURL: URL { URL(string: "https://ncs.io/\(id.lowercased())")! }
    var label: String { artists.isEmpty ? title : "\(artists) - \(title)" }
}

// MARK: - Reading ncs.io search results

enum NCS {
    static func search(_ q: String) async throws -> [Track] {
        var c = URLComponents(string: "https://ncs.io/music-search")!
        c.queryItems = [URLQueryItem(name: "q", value: q)]
        var req = URLRequest(url: c.url!)
        req.setValue(UA, forHTTPHeaderField: "User-Agent")
        req.setValue("text/html", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode != 200 {
            throw Msg("ncs.io answered with error \(h.statusCode). Try again in a minute.")
        }
        let html = String(decoding: data, as: UTF8.self)
        return parse(html)
    }

    static func parse(_ html: String) -> [Track] {
        let ns = html as NSString
        let dl = re(#"href="(?:https?://(?:www\.)?ncs\.io)?/api/download/([^"?#/]+)"#)
        let trackLink = re(#"<a\b[^>]*href="(?:https?://(?:www\.)?ncs\.io)?/([A-Za-z0-9_\-]+)"[^>]*>([\s\S]*?)</a>"#)
        let artistLink = re(#"<a\b[^>]*href="(?:https?://(?:www\.)?ncs\.io)?/artist/[^"]+"[^>]*>([\s\S]*?)</a>"#)

        var tracks: [Track] = []
        var seen = Set<String>()
        var start = 0
        for m in dl.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let id = ns.substring(with: m.range(at: 1))
            // Only look at the HTML between the previous result's download link and this one.
            let window = NSRange(location: start, length: m.range.location - start)
            start = m.range.location + m.range.length
            if seen.contains(id.lowercased()) { continue }
            seen.insert(id.lowercased())

            var title = ""
            for t in trackLink.matches(in: html, range: window) {
                let slug = ns.substring(with: t.range(at: 1))
                guard slug.lowercased() == id.lowercased() else { continue }
                let text = clean(ns.substring(with: t.range(at: 2)))
                if !text.isEmpty { title = text }
            }
            var names: [String] = []
            for a in artistLink.matches(in: html, range: window) {
                let n = clean(ns.substring(with: a.range(at: 1)))
                if !n.isEmpty && !names.contains(n) { names.append(n) }
            }
            if title.isEmpty { title = id.replacingOccurrences(of: "_", with: " ") }
            tracks.append(Track(id: id, title: title, artists: names.joined(separator: ", ")))
        }
        return tracks
    }

    /// The result whose title/artists match the most words of what was typed.
    static func best(_ tracks: [Track], for q: String) -> Track? {
        let words = norm(q).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return tracks.first }
        var best: Track?
        var bestScore = 0
        for t in tracks {
            let title = norm(t.title), all = norm(t.title + " " + t.artists)
            var s = words.filter { all.contains($0) }.count * 10
            if title == norm(q) { s += 100 }                       // exact title
            else if title.contains(norm(q)) { s += 50 }            // whole phrase in title
            if s > bestScore { bestScore = s; best = t }
        }
        return best
    }

    /// The song whose name is exactly what was typed (also accepts "Artist Song" or "Artist - Song").
    static func exact(_ tracks: [Track], for q: String) -> Track? {
        let nq = norm(q)
        return tracks.first { t in
            norm(t.title) == nq || norm(t.artists + " " + t.title) == nq || norm(t.title + " " + t.artists) == nq
        }
    }

    /// Drops songs that share no word with the search (ncs.io adds a featured song to
    /// every search page), and puts the best match first.
    static func relevant(_ tracks: [Track], for q: String) -> [Track] {
        let words = norm(q).split(separator: " ").map(String.init)
        let hits = tracks.filter { t in
            let all = norm(t.title + " " + t.artists)
            return words.contains { all.contains($0) }
        }
        var list = hits.isEmpty ? tracks : hits
        if let b = best(list, for: q), let i = list.firstIndex(where: { $0.id == b.id }) {
            list.insert(list.remove(at: i), at: 0)
        }
        return list
    }

    static func norm(_ s: String) -> String {
        let folded = s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let kept = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    static func clean(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities = ["&amp;": "&", "&quot;": "\"", "&#39;": "'", "&#x27;": "'", "&apos;": "'",
                        "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&#x2F;": "/"]
        for (k, v) in entities { t = t.replacingOccurrences(of: k, with: v) }
        return t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
}

struct Msg: LocalizedError {
    let text: String
    init(_ t: String) { text = t }
    var errorDescription: String? { text }
}

// MARK: - Downloading (with a progress bar)

enum Fetch {
    /// Downloads the whole MP3. ncs.io can answer "206 Partial Content" (only part of the file),
    /// so this keeps asking for the rest with Range requests until it has every byte.
    static func mp3(_ url: URL, progress: @escaping (Double) -> Void) async throws -> (Data, String?) {
        var buf = Data()
        var total: Int?
        var suggested: String?
        for _ in 0..<200 {
            var req = URLRequest(url: url)
            req.setValue(UA, forHTTPHeaderField: "User-Agent")
            req.setValue("https://ncs.io/", forHTTPHeaderField: "Referer")
            req.setValue("bytes=\(buf.count)-", forHTTPHeaderField: "Range")
            let (bytes, resp) = try await URLSession.shared.bytes(for: req)
            guard let h = resp as? HTTPURLResponse else { throw Msg("ncs.io sent an odd answer.") }
            let mime = h.mimeType ?? ""
            if !(200...299).contains(h.statusCode) || mime.contains("html") || mime.contains("json") {
                throw Msg("NCS didn't send an MP3 (error \(h.statusCode)). Use the 🧭 button to grab it on ncs.io.")
            }
            if suggested == nil { suggested = h.suggestedFilename }
            if h.statusCode == 206, let cr = h.value(forHTTPHeaderField: "Content-Range"),
               let slash = cr.lastIndex(of: "/"), let t = Int(cr[cr.index(after: slash)...]) {
                total = t
            } else {
                buf.removeAll()           // a 200 is the whole file from the start
                total = h.expectedContentLength > 0 ? Int(h.expectedContentLength) : nil
            }
            let before = buf.count
            var chunk = [UInt8](); chunk.reserveCapacity(256 * 1024)
            for try await b in bytes {
                chunk.append(b)
                if chunk.count == 256 * 1024 {
                    buf.append(contentsOf: chunk); chunk.removeAll(keepingCapacity: true)
                    if let t = total, t > 0 { progress(Double(buf.count) / Double(t)) }
                }
            }
            buf.append(contentsOf: chunk)
            if let t = total, t > 0 { progress(Double(buf.count) / Double(t)) }
            if h.statusCode == 200 { break }
            guard let t = total else { break }
            if buf.count >= t { break }
            if buf.count == before { throw Msg("NCS stopped sending the song partway. Try again.") }
        }
        if buf.isEmpty { throw Msg("NCS sent an empty file. Try again.") }
        return (buf, suggested)
    }
}

// MARK: - Scratch size

/// Scratch won't save any sound over 10 MB, and NCS MP3s are often bigger. Macs can't make
/// MP3s, so this makes the compressed WAV that Scratch 2 used (IMA ADPCM, 22 kHz mono),
/// which Scratch 3 still opens: about 0.7 MB per minute.
enum ScratchWav {
    static let steps: [Int] = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
        50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337,
        371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878,
        2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630,
        9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
    static let indexMove: [Int] = [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]
    static let rate = 22050
    static let block = 512
    static let perBlock = (512 - 4) * 2 + 1  // 1017 samples per block

    static func make(fromMP3 mp3: Data) throws -> Data {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp3")
        try mp3.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }
        return encode(try decode(tmp))
    }

    /// MP3 → 22,050 Hz mono 16-bit samples, using macOS's own audio decoder.
    static func decode(_ url: URL) throws -> [Int16] {
        let file = try AVAudioFile(forReading: url)
        let inFmt = file.processingFormat
        guard let outFmt = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(rate), channels: 1, interleaved: true),
              let conv = AVAudioConverter(from: inFmt, to: outFmt),
              let inBuf = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: 32768) else {
            throw Msg("Couldn't read that MP3.")
        }
        conv.downmix = true
        var pcm = [Int16]()
        pcm.reserveCapacity(Int(Double(file.length) * Double(rate) / inFmt.sampleRate) + 4096)
        var finished = false
        while true {
            guard let outBuf = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: 16384) else { break }
            var err: NSError?
            let status = conv.convert(to: outBuf, error: &err) { _, outStatus in
                if finished { outStatus.pointee = .endOfStream; return nil }
                do { try file.read(into: inBuf, frameCount: 32768) } catch { inBuf.frameLength = 0 }
                if inBuf.frameLength == 0 { finished = true; outStatus.pointee = .endOfStream; return nil }
                outStatus.pointee = .haveData
                return inBuf
            }
            if let err = err { throw err }
            if outBuf.frameLength > 0, let ch = outBuf.int16ChannelData {
                pcm.append(contentsOf: UnsafeBufferPointer(start: ch[0], count: Int(outBuf.frameLength)))
            }
            if status == .endOfStream || status == .error || (status == .inputRanDry && finished) { break }
        }
        if pcm.isEmpty { throw Msg("Couldn't read that MP3.") }
        return pcm
    }

    /// 16-bit samples → IMA ADPCM WAV, in 512-byte blocks like Scratch 2 made.
    static func encode(_ pcm: [Int16]) -> Data {
        var out = Data()
        out.reserveCapacity((pcm.count / perBlock + 1) * block)
        var index = 0
        var start = 0
        while start < pcm.count {
            func sample(_ i: Int) -> Int { i < pcm.count ? Int(pcm[i]) : 0 }
            var pred = sample(start)
            out.append(contentsOf: le16(pred))
            out.append(UInt8(index)); out.append(0)
            var low: UInt8? = nil
            for i in (start + 1)..<(start + perBlock) {
                var step = steps[index]
                var diff = sample(i) - pred
                var code = 0
                if diff < 0 { code = 8; diff = -diff }
                var vp = step >> 3
                if diff >= step { code |= 4; diff -= step; vp += step }
                step >>= 1
                if diff >= step { code |= 2; diff -= step; vp += step }
                step >>= 1
                if diff >= step { code |= 1; vp += step }
                pred = code & 8 != 0 ? pred - vp : pred + vp
                pred = max(-32768, min(32767, pred))
                index = max(0, min(88, index + indexMove[code]))
                if let l = low { out.append(l | UInt8(code << 4)); low = nil } else { low = UInt8(code) }
            }
            start += perBlock
        }
        var fmt = Data()
        fmt.append(contentsOf: le16(0x11)); fmt.append(contentsOf: le16(1))            // IMA ADPCM, mono
        fmt.append(contentsOf: le32(rate)); fmt.append(contentsOf: le32(rate * block / perBlock))
        fmt.append(contentsOf: le16(block)); fmt.append(contentsOf: le16(4))
        fmt.append(contentsOf: le16(2)); fmt.append(contentsOf: le16(perBlock))
        var body = Data("WAVE".utf8)
        body.append(Data("fmt ".utf8)); body.append(contentsOf: le32(fmt.count)); body.append(fmt)
        body.append(Data("fact".utf8)); body.append(contentsOf: le32(4)); body.append(contentsOf: le32(pcm.count))
        body.append(Data("data".utf8)); body.append(contentsOf: le32(out.count)); body.append(out)
        var wav = Data("RIFF".utf8)
        wav.append(contentsOf: le32(body.count)); wav.append(body)
        return wav
    }

    static func le16(_ v: Int) -> [UInt8] { let u = UInt16(truncatingIfNeeded: v); return [UInt8(u & 0xFF), UInt8(u >> 8)] }
    static func le32(_ v: Int) -> [UInt8] { let u = UInt32(truncatingIfNeeded: v); return (0..<4).map { UInt8((u >> (8 * $0)) & 0xFF) } }
}

// MARK: - State shown in the window

final class Model: ObservableObject {
    @Published var query = ""
    @Published var results: [Track] = []
    @Published var status = "Type a song name and press Enter."
    @Published var busy = false
    @Published var progress: Double = 0
    @Published var downloading: String?   // track id
    @Published var lastFile: URL?
    @Published var isError = false
    @Published var scratchSize = UserDefaults.standard.bool(forKey: "scratchSize") {
        didSet { UserDefaults.standard.set(scratchSize, forKey: "scratchSize") }
    }

    func submit() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !busy else { return }
        busy = true; isError = false; results = []; lastFile = nil
        status = "Searching NCS for “\(q)”…"
        Task {
            do {
                let found = try await NCS.search(q)
                await MainActor.run {
                    self.results = NCS.relevant(found, for: q)
                    if found.isEmpty {
                        self.busy = false; self.isError = true
                        self.status = "No NCS songs found for “\(q)”. Check the spelling, or try the artist's name."
                    } else if let pick = NCS.exact(found, for: q) {
                        self.busy = false
                        self.results = [pick] + self.results.filter { $0.id != pick.id }
                        self.download(pick)
                    } else {
                        self.busy = false
                        self.status = "No NCS song is called exactly “\(q)”. Close matches are below. Click ⬇︎ to download one."
                    }
                }
            } catch {
                await MainActor.run {
                    self.busy = false; self.isError = true
                    self.status = "Couldn't reach ncs.io: \(error.localizedDescription)"
                }
            }
        }
    }

    func download(_ t: Track) {
        guard downloading == nil else { return }
        downloading = t.id; progress = 0; isError = false; lastFile = nil
        status = "Downloading \(t.label)…"
        Task {
            do {
                let (mp3, suggested) = try await Fetch.mp3(t.downloadURL) { p in
                    DispatchQueue.main.async { self.progress = p }
                }
                var data = mp3, ext = "mp3"
                if self.scratchSize {
                    await MainActor.run { self.status = "Making “\(t.label)” Scratch-size…" }
                    data = try ScratchWav.make(fromMP3: mp3)
                    ext = "wav"
                    if data.count > 10_000_000 {
                        throw Msg("This song is too long for Scratch even at Scratch size (\(data.count / 1_000_000) MB; the limit is 10 MB).")
                    }
                }
                await MainActor.run { self.save(t, data, suggested, ext) }
            } catch {
                await MainActor.run {
                    self.downloading = nil; self.isError = true
                    self.status = "Download failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func save(_ t: Track, _ data: Data, _ suggested: String?, _ ext: String) {
        downloading = nil
        // ncs.io's own file names are random letters, so always use "Artist - Song.mp3".
        _ = suggested
        let name = (t.label + (ext == "wav" ? " (Scratch).wav" : ".mp3")).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let dest = unique(downloads().appendingPathComponent(name))
        do {
            try data.write(to: dest)
            lastFile = dest
            status = "Saved “\(dest.lastPathComponent)” to Downloads."
            NSSound(named: "Glass")?.play()
        } catch {
            isError = true; status = "Couldn't save to Downloads: \(error.localizedDescription)"
        }
    }

    func downloads() -> URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    }

    func unique(_ url: URL) -> URL {
        var u = url, n = 2
        let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        while FileManager.default.fileExists(atPath: u.path) {
            u = url.deletingLastPathComponent().appendingPathComponent("\(base) (\(n)).\(ext)"); n += 1
        }
        return u
    }
}

// MARK: - Window

extension Color {
    static let bg = Color(red: 0x10 / 255, green: 0x10 / 255, blue: 0x14 / 255)
    static let card = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x24 / 255)
    static let accent = Color(red: 0x22 / 255, green: 0xD3 / 255, blue: 0xEE / 255)
    static let dim = Color(white: 0.6)
    static let bad = Color(red: 1, green: 0.45, blue: 0.45)
}

struct ContentView: View {
    @ObservedObject var m: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                if let icon = NSApp.applicationIconImage {
                    Image(nsImage: icon).resizable().frame(width: 34, height: 34)
                }
                Text("BeatLasso").font(.system(size: 22, weight: .bold)).foregroundColor(.white)
            }.padding(.top, 18)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.dim)
                TextField("Song name, e.g. Fade or Alan Walker Spectre", text: $m.query)
                    .textFieldStyle(.plain).font(.system(size: 15)).foregroundColor(.white)
                    .onSubmit { m.submit() }
                if m.busy { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.card))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accent.opacity(0.5), lineWidth: 1))

            Toggle(isOn: $m.scratchSize) {
                Text("Scratch size: save a smaller WAV that fits Scratch's 10 MB limit")
                    .font(.system(size: 12)).foregroundColor(.dim)
            }
            .toggleStyle(.checkbox)

            VStack(alignment: .leading, spacing: 8) {
                Text(m.status).font(.system(size: 13)).foregroundColor(m.isError ? .bad : .dim)
                    .fixedSize(horizontal: false, vertical: true)
                if m.downloading != nil {
                    ProgressView(value: m.progress).tint(.accent)
                }
                if let f = m.lastFile {
                    HStack(spacing: 14) {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([f]) }
                        Button("Play") { NSWorkspace.shared.open(f) }
                    }.font(.system(size: 13, weight: .medium))
                }
            }

            if !m.results.isEmpty {
                Text("RESULTS").font(.system(size: 11, weight: .semibold)).foregroundColor(.dim).padding(.top, 4)
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(m.results) { t in row(t) }
                    }
                }
            }
            Spacer(minLength: 0)
            Text("Free music from NoCopyrightSounds. If you use a song in a video, put the credit from its ncs.io page in your description.")
                .font(.system(size: 11)).foregroundColor(.dim).padding(.bottom, 12)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .frame(minWidth: 440, minHeight: 520)
        .background(Color.bg)
    }

    func row(_ t: Track) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.system(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                if !t.artists.isEmpty {
                    Text(t.artists).font(.system(size: 12)).foregroundColor(.dim).lineLimit(1)
                }
            }
            Spacer()
            Button { NSWorkspace.shared.open(t.pageURL) } label: { Image(systemName: "safari") }
                .buttonStyle(.plain).foregroundColor(.dim).help("Open on ncs.io")
            Button { m.download(t) } label: {
                Image(systemName: m.downloading == t.id ? "hourglass" : "arrow.down.circle.fill")
                    .font(.system(size: 18))
            }
            .buttonStyle(.plain).foregroundColor(.accent).disabled(m.downloading != nil).help("Download MP3")
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.card))
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let model = Model()
if CommandLine.arguments.count > 1 {
    model.query = CommandLine.arguments.dropFirst().joined(separator: " ")
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
// Dock icon (icon.png sits next to this file)
let iconPath = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("icon.png").path
if let icon = NSImage(contentsOfFile: iconPath) { app.applicationIconImage = icon }

// Menu so ⌘Q, ⌘W and copy/paste in the search box work
let mainMenu = NSMenu()
let appItem = NSMenuItem()
mainMenu.addItem(appItem)
let appMenu = NSMenu()
appMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
appMenu.addItem(withTitle: "Quit BeatLasso", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
appItem.submenu = appMenu
let editItem = NSMenuItem()
mainMenu.addItem(editItem)
let editMenu = NSMenu(title: "Edit")
editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
editItem.submenu = editMenu
app.mainMenu = mainMenu

let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
                      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                      backing: .buffered, defer: false)
window.title = "BeatLasso"
window.titlebarAppearsTransparent = true
window.backgroundColor = NSColor(red: 0x10 / 255, green: 0x10 / 255, blue: 0x14 / 255, alpha: 1)
window.appearance = NSAppearance(named: .darkAqua)
window.isReleasedWhenClosed = false
window.contentView = NSHostingView(rootView: ContentView(m: model))
window.center()
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
if !model.query.isEmpty { model.submit() }

withExtendedLifetime(delegate) {
    app.run()
}
