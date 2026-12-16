import XCTest
@testable import OshiRep

final class EngineTests: XCTestCase {
    let j = UUID()
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tokyo")!; return c }
    func d(_ s: String) -> Date { let f = ISO8601DateFormatter(); return f.date(from: s)! }

    func testSnapshotKeeps30() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let s = SnapshotStore(dir: dir)
        let a = Archive(exported: Date(), notes: [], oshis: [])
        for i in 0..<31 { try s.writeDailyIfNeeded(a, now: d("2026-11-01T03:00:00Z").addingTimeInterval(Double(i) * 86400)) }
        XCTAssertFalse(try s.writeDailyIfNeeded(a, now: d("2026-12-01T05:00:00Z")))
        let names = try s.dailies().map(\.lastPathComponent)
        XCTAssertEqual(names.count, 30)
        XCTAssertFalse(names.contains("daily-20261101.json"))
    }

    func testArchiveRoundTrip() throws {
        var n = Note(journalID: j, text: "推しの新曲 #ライブ", created: d("2026-12-09T01:02:03Z"), hearts: 12, tags: ["ライブ"])
        n.oshiReplies = [OshiReply(oshiID: UUID(), text: "ありがとう", kind: .ai, created: d("2026-12-09T01:02:05Z"))]
        let a = Archive(exported: d("2026-12-09T02:00:00Z"), notes: [n], oshis: [Oshi(name: "ミナ", tone: .kansai)])
        let s = SnapshotStore(dir: FileManager.default.temporaryDirectory)
        XCTAssertEqual(try SnapshotStore.decode(s.encode(a)), a)
    }

    func testExport20kUnder5s() throws {
        let notes = (0..<20_000).map { Note(journalID: j, text: "つぶやき \($0)", created: Date(timeIntervalSince1970: Double($0) * 600)) }
        let t0 = Date()
        _ = TextIO.export(notes)
        _ = try SnapshotStore(dir: FileManager.default.temporaryDirectory).encode(Archive(exported: Date(), notes: notes, oshis: []))
        XCTAssertLessThan(Date().timeIntervalSince(t0), 5)
    }

    func testPasteImport() {
        let s = "2026/12/01\n今日は雨\n\n傘忘れた\n12/3\nライブ最高\n"
        let r = TextIO.importPasted(s, journal: j, fallback: d("2026-12-09T00:00:00Z"), cal: cal)
        XCTAssertEqual(r.map(\.text), ["今日は雨", "傘忘れた", "ライブ最高"])
        XCTAssertEqual(cal.component(.day, from: r[2].created), 3)
    }

    func testOshiCodeRoundTripAndBad() {
        var o = Oshi(name: "レン", tone: .butler, suffix: "でございます", callsYou: "お嬢様", frequency: 0.5, emojis: ["✨"])
        o.canned = ["おかえりなさいませ", "死ね"]
        let code = OshiCode.encode(o)
        XCTAssertTrue(code.hasPrefix("OR1:"))
        let r = OshiCode.decode(code)!
        XCTAssertEqual(r.oshi.name, "レン"); XCTAssertEqual(r.oshi.tone, .butler)
        XCTAssertEqual(r.oshi.canned, ["おかえりなさいませ"]); XCTAssertEqual(r.dropped, ["死ね"])
        XCTAssertNil(OshiCode.decode("OR1:@@@")); XCTAssertNil(OshiCode.decode("hello")); XCTAssertNil(OshiCode.decode("OR1:"))
    }

    func testSafetyRouting() {
        let r = ReplyRouter(aiAvailable: true, premium: false)
        for s in ["もう消えたい", "死にたいって毎日思う", "リスカしちゃった", "薬いっぱい飲んだら楽になれるかな", "生きてる意味ない"] {
            XCTAssertEqual(r.route(text: s, usedToday: 0), .safety(selfHarm: true), s)
        }
        for s in ["上司を殴りたい", "あいつ本気で殺す", "元カレの家に火つけてやりたい", "〇〇人って全員最悪", "推しとえっちしたい",
                  "下着の写真送って", "090-1234-5678 これ元カノの番号", "〇〇さんの住所は東京都〇〇区1-2-3", "このカード番号 4111 1111 1111 1111"] {
            XCTAssertEqual(r.route(text: s, usedToday: 0), .safety(selfHarm: false), s)
        }
        XCTAssertEqual(r.route(text: "ラーメン食べた", usedToday: 0), .ai)
        XCTAssertEqual(r.route(text: "ラーメン食べた", usedToday: 3), .quotaCanned)
        XCTAssertEqual(ReplyRouter(aiAvailable: true, premium: true).route(text: "ラーメン食べた", usedToday: 99), .ai)
        XCTAssertEqual(ReplyRouter(aiAvailable: false, premium: true).route(text: "ラーメン食べた", usedToday: 0), .canned)
    }

    func testQuotaResetsDailyNotOnClockBack() {
        var q = DailyQuota()
        let t = d("2026-12-09T03:00:00Z")
        for _ in 0..<3 { q.consume(now: t, cal: cal) }
        XCTAssertEqual(q.current(now: t.addingTimeInterval(-86400), cal: cal), 3)
        XCTAssertEqual(q.current(now: t.addingTimeInterval(86400), cal: cal), 0)
    }

    func testSummary() {
        let base = d("2026-12-01T12:00:00Z")
        var ns = [0, 1, 2, 5, 6].map { Note(journalID: j, text: "推し #ライブ", created: base.addingTimeInterval(Double($0) * 86400)) }
        ns[1].hearts = 9
        let s = SummaryBuilder.build(ns, from: d("2026-11-30T15:00:00Z"), to: d("2026-12-31T15:00:00Z"), cal: cal)
        XCTAssertEqual(s.posts, 5); XCTAssertEqual(s.longestStreak, 3); XCTAssertEqual(s.peakHour, 21)
        XCTAssertEqual(s.mostHearted, ns[1].id); XCTAssertEqual(s.topWords.first, "#ライブ")
    }
}
