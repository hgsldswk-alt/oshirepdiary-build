import XCTest
@testable import OshiRep

@MainActor
final class AppLogicTests: XCTestCase {
    func testSearchPlusAndMinusWords() {
        XCTAssertTrue(SearchView.matches("カフェで作業した", query: "カフェ"))
        XCTAssertFalse(SearchView.matches("カフェで仕事", query: "カフェ -仕事"))
        XCTAssertTrue(SearchView.matches("Cafe day", query: "cafe -work"))
        XCTAssertFalse(SearchView.matches("Cafe day", query: "cafe tea"))
    }

    func testTrendsCountTagsThisWeekOnly() {
        let j = UUID(), now = Date()
        var a = Note(journalID: j, text: "#ライブ 最高", created: now); a.tags = ["#ライブ"]
        var b = Note(journalID: j, text: "#ライブ また行きたい", created: now.addingTimeInterval(-3600)); b.tags = ["#ライブ"]
        var old = Note(journalID: j, text: "#旅行", created: now.addingTimeInterval(-10 * 86400)); old.tags = ["#旅行"]
        let t = SearchView.trends([a, b, old], now: now)
        XCTAssertEqual(t.first?.0, "#ライブ"); XCTAssertEqual(t.first?.1, 2)
        XCTAssertFalse(t.contains { $0.0 == "#旅行" })
    }

    func testCannedRepliesExistForEveryToneAndUseOwnLinesFirst() {
        for tone in Oshi.Tone.allCases {
            let o = Oshi(name: "A", tone: tone)
            XCTAssertFalse(Replier.canned(o, seed: 3).isEmpty)
            XCTAssertGreaterThanOrEqual(Replier.lines(tone).count, 8)
        }
        var mine = Oshi(name: "B"); mine.canned = ["おかえり", "殺す"]
        for s in 0..<4 { XCTAssertEqual(Replier.canned(mine, seed: s), "おかえり") }  // unsafe custom line never used
    }

    func testStoreDeleteUndoAndPurgeAfter30Days() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let s = DiaryStore(root: root)
        s.post("テスト")
        let id = try XCTUnwrap(s.journalNotes.first?.id)
        s.delete(id)
        XCTAssertTrue(s.journalNotes.isEmpty)
        s.undoDelete(id)
        XCTAssertEqual(s.journalNotes.count, 1)
        s.update(id) { $0.deletedAt = Date().addingTimeInterval(-31 * 86400) }
        let reopened = DiaryStore(root: root)
        XCTAssertNil(reopened.note(id), "purged after 30 days")
    }

    func testStreakCountsBackFromYesterdayWhenTodayEmpty() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let s = DiaryStore(root: root), cal = Calendar.current, now = Date()
        for back in 1...3 { s.notes.append(Note(journalID: s.journalID, text: "x", created: cal.date(byAdding: .day, value: -back, to: now)!)) }
        XCTAssertEqual(s.currentStreak(now: now), 3)
    }

    func testHeatLevels() {
        XCTAssertEqual(CalendarScreen.heat(0), .white)
        XCTAssertNotEqual(CalendarScreen.heat(2), CalendarScreen.heat(7))
    }
}
