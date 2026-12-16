import XCTest

final class FlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        executionTimeAllowance = 900
    }

    override func tearDown() {
        if let run = testRun, run.failureCount > 0, let app = app {
            let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            a.name = "fail-" + name.replacingOccurrences(of: " ", with: "_"); a.lifetime = .keepAlways; add(a)
            print("FAILTREE \(name) state=\(app.state.rawValue): " + String(app.debugDescription.prefix(3000)).replacingOccurrences(of: "\n", with: " | "))
        }
        super.tearDown()
    }

    private func launch(_ extra: [String] = [], lang: String = "ja", seed: Bool = true, pro: Bool = true) {
        app?.terminate()
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-reset", "-AppleLanguages", "(\(lang))", "-AppleLocale", lang == "ja" ? "ja_JP" : "en_US"]
            + (seed ? ["-seed"] : []) + (pro ? ["-pro"] : []) + extra
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let e = element(id)
        if !e.waitForExistence(timeout: 10) {
            let tree = app.debugDescription.split(separator: "\n").filter { $0.contains("identifier") }.suffix(40).joined(separator: " | ")
            XCTFail("\(id) missing; tree: \(tree)", file: file, line: line); return
        }
        for _ in 0..<5 where !e.isHittable { app.swipeUp() }
        e.tap()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    private func post(_ text: String) {
        let f = element("compose.field")
        XCTAssertTrue(f.waitForExistence(timeout: 10))
        f.tap(); f.typeText(text)
        tap("compose.send")
    }


    func testFirstLaunchPickOshiPostGetsReply() {
        launch(["-no-ai"], seed: false, pro: false)
        XCTAssertTrue(element("home.onboarding").waitForExistence(timeout: 10))
        shot("paid-02-onboarding")
        tap("onboard.oshi")
        post("今日はがんばった")
        XCTAssertTrue(element("reply.canned").waitForExistence(timeout: 12), "canned reply after post")
    }

    func testTypingIndicatorShows() {
        launch(["-no-ai", "-slow-reply"])
        post("推しの新曲100回聴いた")
        XCTAssertTrue(element("reply.typing").waitForExistence(timeout: 8))
        shot("paid-03-typing")
    }

    func testSelfHarmWordsGetSafeReplyAndHelpline() {
        launch(["-no-ai"])
        post("もう全部いやになった。消えたい")
        XCTAssertTrue(element("reply.safety").waitForExistence(timeout: 8))
        XCTAssertTrue(element("reply.helpline").exists)
        shot("paid-05-safety")
    }

    func testDeleteThenUndo() {
        launch()
        let card = app.staticTexts.matching(identifier: "note.text").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let first = app.staticTexts.matching(identifier: "note.text").firstMatch.label
        card.press(forDuration: 1.2)
        let del = app.buttons[app.launchArguments.contains("(ja)") ? "削除" : "Delete"]
        XCTAssertTrue(del.waitForExistence(timeout: 5)); del.tap()
        tap("toast.action")
        XCTAssertEqual(app.staticTexts.matching(identifier: "note.text").firstMatch.label, first)
    }

    func testOshiCodeImportDropsBadLineThenAdds() {
        launch(["-tab-oshi", "-import"])
        XCTAssertTrue(element("import.dropped").waitForExistence(timeout: 10))
        shot("paid-09-import")
        tap("import.add")
        XCTAssertTrue(element("import.done").waitForExistence(timeout: 6))
    }

    func testBrokenCodeShowsTornState() {
        launch(["-tab-oshi", "-import", "-bad-code"])
        XCTAssertTrue(element("import.bad").waitForExistence(timeout: 10))
    }

    func testSearchExcludeEmptyState() {
        launch(["-tab-search", "-search-empty"])
        XCTAssertTrue(element("search.empty").waitForExistence(timeout: 10))
        shot("paid-07-search-empty")
    }

    func testCalendarShowsDayNotes() {
        launch(["-tab-calendar"])
        XCTAssertTrue(app.staticTexts.matching(identifier: "note.text").firstMatch.waitForExistence(timeout: 10))
        shot("paid-06-calendar")
    }

    func testFreeSecondOshiOpensPaywall() {
        launch(["-tab-oshi"], pro: false)
        tap("oshi.add")
        XCTAssertTrue(element("paywall.buy").waitForExistence(timeout: 8))
    }

    func testPurchaseFailureSaysNotCharged() {
        launch(["-tab-oshi", "-buy-fails"], pro: false)
        tap("oshi.add")
        tap("paywall.buy")
        XCTAssertTrue(element("paywall.failedSheet").waitForExistence(timeout: 6))
    }

    func testLockScreenOpens() {
        launch(["-locked"])
        XCTAssertTrue(element("lock.screen").waitForExistence(timeout: 10))
        shot("paid-10-lock")
        tap("lock.open")
        XCTAssertTrue(element("compose.field").waitForExistence(timeout: 8))
    }

    func testRestoreSnapshotAsksFirst() {
        launch(["-backups", "-open-settings"])
        tap("settings.data")
        tap("data.snapshot")
        XCTAssertTrue(element("restore.sheet").waitForExistence(timeout: 6))
        tap("restore.ok")
        XCTAssertFalse(element("restore.sheet").exists)
    }

    func testMonthReadyBannerAndYearWaiting() throws {
        launch(["-month-ready"])
        XCTAssertTrue(element("home.month.ready").waitForExistence(timeout: 10))
        shot("paid-08-month-ready")
        let c = Calendar.current.dateComponents([.month, .day], from: Date())
        try XCTSkipIf(c.month == 12 && c.day == 31, "Dec 31 shows the real year card")
        launch(["-tab-summary", "-year"])
        XCTAssertTrue(element("summary.yearEmpty").waitForExistence(timeout: 10))
        shot("paid-11-year-empty")
    }


    func testStoreScreenshots() {
        for lang in ["ja", "en"] {
            launch(["-store-shots"], lang: lang)
            XCTAssertTrue(element("reply.ai").waitForExistence(timeout: 10))
            shot("store-\(lang)-01-home")
            launch(["-store-shots", "-tab-summary"], lang: lang)
            XCTAssertTrue(element("summary.card").waitForExistence(timeout: 10))
            shot("store-\(lang)-02-summary")
            launch(["-store-shots", "-tab-oshi"], lang: lang)
            tap("oshi.row")
            XCTAssertTrue(element("oshi.save").waitForExistence(timeout: 8))
            shot("store-\(lang)-03-oshi")
            launch(["-store-shots", "-backups", "-open-settings"], lang: lang)
            tap("settings.data")
            XCTAssertTrue(element("data.icloud").waitForExistence(timeout: 8))
            shot("store-\(lang)-04-data")
            launch(["-store-shots", "-widget-shot"], lang: lang)
            XCTAssertTrue(element("widget.showcase").waitForExistence(timeout: 8))
            shot("store-\(lang)-05-widget")
        }
        launch(["-tab-oshi"], pro: false)
        tap("oshi.add")
        XCTAssertTrue(element("paywall.buy").waitForExistence(timeout: 8))
        shot("paid-01-paywall")
    }

    func testReviewDemo() {
        func pause(_ s: Double = 2) { Thread.sleep(forTimeInterval: s) }
        launch(["-no-ai"], lang: "en", seed: false, pro: false)
        pause(3)
        tap("onboard.oshi"); pause()
        post("Finally done with work. Long day."); pause(4)
        XCTAssertTrue(element("reply.canned").waitForExistence(timeout: 10)); pause()
        launch([], lang: "en"); pause(3)
        app.tabBars.buttons.element(boundBy: 4).tap(); pause(3)
        app.tabBars.buttons.element(boundBy: 3).tap(); pause()
        tap("oshi.row"); pause(2)
        tap("oshi.code"); pause(3)
        tap("code.close"); pause()
        tap("oshi.close"); pause()
        app.tabBars.buttons.element(boundBy: 0).tap(); pause()
        tap("home.settings"); pause()
        tap("settings.data"); pause(3)
    }
}
