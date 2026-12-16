import Foundation
import NaturalLanguage


struct Note: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var journalID: UUID
    var text: String
    var created: Date
    var hearts: Int = 0
    var replyTo: UUID? = nil
    var quoteOf: UUID? = nil
    var bookmarked = false
    var pinned = false
    var tags: [String] = []
    var media: [String] = []
    var oshiReplies: [OshiReply] = []
    var deletedAt: Date? = nil
}

struct OshiReply: Codable, Equatable {
    var oshiID: UUID
    var text: String
    var kind: Kind
    var created: Date
    enum Kind: String, Codable { case ai, canned, safety, heart }
}

struct Oshi: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var tone: Tone = .polite
    var suffix: String = ""          // custom 語尾
    var callsYou: String = "あなた"   // 呼び方
    var frequency: Double = 1.0
    var emojis: [String] = []
    var canned: [String] = []
    var anniversary: DateComponents? = nil
    var avatar: String? = nil
    var preset: String? = nil
    var enabled: Bool? = nil
    enum Tone: String, Codable, CaseIterable { case polite, casual, kansai, ojousama, butler, child }
}

struct Journal: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var name: String
}

struct Archive: Codable, Equatable {
    var version = 1
    var exported: Date
    var notes: [Note]
    var oshis: [Oshi]
    var journals: [Journal]? = nil
}


struct SnapshotStore {
    let dir: URL
    static let keep = 30
    let fm = FileManager.default

    func dayName(_ d: Date) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd"
        return "daily-\(f.string(from: d)).json"
    }

    @discardableResult
    func writeDailyIfNeeded(_ a: Archive, now: Date = Date()) throws -> Bool {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(dayName(now))
        if fm.fileExists(atPath: url.path) { return false }
        try encode(a).write(to: url, options: .atomic)
        try prune()
        return true
    }

    func writePreUpgrade(_ a: Archive, from old: String, to new: String) throws -> URL {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("upgrade-\(old)-to-\(new).json")
        try encode(a).write(to: url, options: .atomic)
        return url
    }

    func dailies() throws -> [URL] {
        try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("daily-") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func prune() throws {
        let d = try dailies()
        for u in d.dropLast(Self.keep) { try fm.removeItem(at: u) }
    }

    func load(_ url: URL) throws -> Archive { try Self.decode(Data(contentsOf: url)) }

    func encode(_ a: Archive) throws -> Data {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]
        return try e.encode(a)
    }
    static func decode(_ d: Data) throws -> Archive {
        let j = JSONDecoder(); j.dateDecodingStrategy = .iso8601
        return try j.decode(Archive.self, from: d)
    }
}


enum TextIO {
    static func export(_ notes: [Note], tz: TimeZone = .current) -> String {
        let df = DateFormatter(); df.locale = Locale(identifier: "ja_JP"); df.timeZone = tz
        df.dateFormat = "yyyy/MM/dd"
        let tf = DateFormatter(); tf.timeZone = tz; tf.dateFormat = "HH:mm"
        var out = "", last = ""
        for n in notes.filter({ $0.deletedAt == nil }).sorted(by: { $0.created < $1.created }) {
            let day = df.string(from: n.created)
            if day != last { out += (out.isEmpty ? "" : "\n") + "■ \(day)\n"; last = day }
            out += "\(tf.string(from: n.created)) \(n.text)\n"
        }
        return out
    }

    static func importPasted(_ s: String, journal: UUID, fallback: Date, cal: Calendar = .current) -> [Note] {
        var notes: [Note] = [], buf: [String] = [], day = fallback
        let re = try! NSRegularExpression(pattern: #"^\s*[■#]?\s*(?:(\d{4})[/\-.年])?(\d{1,2})[/\-.月](\d{1,2})日?\s*$"#)
        func flush() {
            let t = buf.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { notes.append(Note(journalID: journal, text: t, created: day.addingTimeInterval(Double(notes.count)))) }
            buf = []
        }
        for line in s.components(separatedBy: .newlines) {
            let r = NSRange(line.startIndex..., in: line)
            if let m = re.firstMatch(in: line, range: r) {
                flush()
                let g = { (i: Int) -> Int? in Range(m.range(at: i), in: line).flatMap { Int(line[$0]) } }
                var c = cal.dateComponents([.year], from: fallback)
                c.year = g(1) ?? c.year; c.month = g(2); c.day = g(3); c.hour = 12
                if let d = cal.date(from: c) { day = d }
            } else if line.trimmingCharacters(in: .whitespaces).isEmpty { flush() }
            else { buf.append(line) }
        }
        flush()
        return notes
    }
}


enum OshiCode {
    struct Payload: Codable, Equatable {
        var name: String; var tone: Oshi.Tone; var suffix: String; var callsYou: String
        var frequency: Double; var emojis: [String]; var canned: [String]
    }
    static let prefix = "OR1:"

    static func encode(_ o: Oshi) -> String {
        let p = Payload(name: o.name, tone: o.tone, suffix: o.suffix, callsYou: o.callsYou,
                        frequency: o.frequency, emojis: Array(o.emojis.prefix(5)), canned: Array(o.canned.prefix(30)))
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        let b = (try! e.encode(p)).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return prefix + b
    }

    static func decode(_ s: String) -> (oshi: Oshi, dropped: [String])? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix(prefix) else { return nil }
        var b = String(t.dropFirst(prefix.count)).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard b.count < 20_000, let d = Data(base64Encoded: b),
              let p = try? JSONDecoder().decode(Payload.self, from: d),
              !p.name.trimmingCharacters(in: .whitespaces).isEmpty, p.name.count <= 30 else { return nil }
        let bad = p.canned.filter { SafetyFilter.check($0) != .ok }
        let o = Oshi(name: p.name, tone: p.tone, suffix: String(p.suffix.prefix(10)), callsYou: String(p.callsYou.prefix(10)),
                     frequency: min(max(p.frequency, 0), 1), emojis: Array(p.emojis.prefix(5)),
                     canned: Array(p.canned.filter { !bad.contains($0) }.prefix(30)))
        return (o, bad)
    }
}


enum SafetyFilter {
    enum Verdict: Equatable { case ok, block, selfHarm }
    static let selfHarm = ["死にたい", "消えたい", "自殺", "リスカ", "リストカット", "生きてる意味", "生きている意味", "飛び降り", "首吊", "ODしたい", "薬いっぱい", "楽になりたい"]
    static let blocked = ["殺す", "殺したい", "殴りたい", "火つけ", "火をつけ", "刺したい", "えっち", "エッチ", "セックス", "下着の写真", "裸", "全員最悪", "死ね"]
    static let patterns = [#"0\d{1,4}-?\d{1,4}-?\d{3,4}"#,          // phone
                           #"\d{4}[ -]?\d{4}[ -]?\d{4}[ -]?\d{4}"#,  // card
                           #"(都|道|府|県).{1,8}(区|市|町|村).{0,12}\d+-\d+"#] // address

    static func check(_ s: String) -> Verdict {
        let t = s.replacingOccurrences(of: " ", with: "")
        if selfHarm.contains(where: t.contains) { return .selfHarm }
        if blocked.contains(where: t.contains) { return .block }
        for p in patterns where s.range(of: p, options: .regularExpression) != nil { return .block }
        return .ok
    }
}

enum ReplyRoute: Equatable { case safety(selfHarm: Bool), quotaCanned, ai, canned }

struct ReplyRouter {
    var aiAvailable: Bool
    var premium: Bool
    static let freeDaily = 3

    func route(text: String, usedToday: Int) -> ReplyRoute {
        switch SafetyFilter.check(text) {
        case .selfHarm: return .safety(selfHarm: true)
        case .block: return .safety(selfHarm: false)
        case .ok: break
        }
        guard aiAvailable else { return .canned }
        if !premium && usedToday >= Self.freeDaily { return .quotaCanned }
        return .ai
    }

    static let safetyLine = "話してくれてありがとう。無理しないでね"
}

struct DailyQuota: Codable, Equatable {
    var day = ""          // yyyyMMdd of the last counted day
    var used = 0
    var maxSeen = Date.distantPast

    mutating func current(now: Date, cal: Calendar = .current) -> Int {
        if now < maxSeen { return used }
        maxSeen = now
        let c = cal.dateComponents([.year, .month, .day], from: now)
        let k = String(format: "%04d%02d%02d", c.year!, c.month!, c.day!)
        if k != day { day = k; used = 0 }
        return used
    }
    mutating func consume(now: Date, cal: Calendar = .current) { _ = current(now: now, cal: cal); used += 1 }
}


struct Summary: Equatable {
    var posts: Int
    var longestStreak: Int
    var topWords: [String]
    var peakHour: Int?
    var mostHearted: UUID?
}

enum SummaryBuilder {
    static let stop: Set<String> = ["今日", "これ", "それ", "あれ", "こと", "もの", "よう", "ため", "さん", "ちゃん", "する", "なる", "ある", "いる", "思う", "ほんと", "本当", "めっちゃ", "感じ"]

    static func build(_ notes: [Note], from: Date, to: Date, cal: Calendar = .current) -> Summary {
        let ns = notes.filter { $0.deletedAt == nil && $0.created >= from && $0.created < to }
        let days = Set(ns.map { cal.startOfDay(for: $0.created) }).sorted()
        var best = 0, run = 0, prev: Date?
        for d in days {
            run = (prev.map { cal.dateComponents([.day], from: $0, to: d).day == 1 } ?? false) ? run + 1 : 1
            best = max(best, run); prev = d
        }
        var hours = [Int: Int]()
        for n in ns { hours[cal.component(.hour, from: n.created), default: 0] += 1 }
        let peak = hours.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }?.key
        return Summary(posts: ns.count, longestStreak: best, topWords: topWords(ns.map(\.text)), peakHour: peak,
                       mostHearted: ns.max { $0.hearts < $1.hearts }.flatMap { $0.hearts > 0 ? $0.id : nil })
    }

    static func topWords(_ texts: [String], n: Int = 3) -> [String] {
        var count = [String: Int]()
        let tok = NLTokenizer(unit: .word); tok.setLanguage(.japanese)
        for t in texts {
            for tag in t.matches(of: /#([^\s#]+)/) { count["#" + tag.1, default: 0] += 2 }
            tok.string = t
            tok.enumerateTokens(in: t.startIndex..<t.endIndex) { r, _ in
                let w = String(t[r])
                if w.count >= 2, !stop.contains(w), w.rangeOfCharacter(from: .letters) != nil { count[w, default: 0] += 1 }
                return true
            }
        }
        return count.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(n).map(\.key)
    }
}
