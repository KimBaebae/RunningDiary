import XCTest

@MainActor
final class ScreenFlowTests: XCTestCase {
    func testMainCalendarSettingsFlow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        defer { app.terminate() }
        tap(app.buttons["daily.calendar"], afterCapture: "01-main")
        tap(app.buttons["calendar.returnToDiary"], afterCapture: "02-calendar")
        tap(app.buttons["daily.settings"])
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 10))
        capture("03-settings")
    }

    func testMockLoginFlow() {
        let app = makeApp(arguments: ["--ui-login"])
        defer { app.terminate() }
        tap(app.buttons["login.apple"], afterCapture: "06-login-mock")
        XCTAssertTrue(app.buttons["daily.calendar"].waitForExistence(timeout: 10))
        capture("07-login-main")
    }

    func testMigrationFailureRetryFlow() {
        let app = makeApp(arguments: ["--ui-migration-failure"])
        defer { app.terminate() }
        XCTAssertTrue(app.staticTexts["테스트 연결이 끊겼어요. 다시 시도해 주세요."].waitForExistence(timeout: 10))
        capture("08-migration-failed")
        XCTAssertFalse(app.buttons["daily.calendar"].exists)
        tap(app.buttons["migration.retry"])
        XCTAssertTrue(app.buttons["daily.calendar"].waitForExistence(timeout: 10))
        capture("10-migration-retry-complete")
    }

    func testRequiredMigrationAtLaunch() {
        let app = makeApp(arguments: ["--ui-migration-slow"])
        defer { app.terminate() }
        XCTAssertTrue(app.staticTexts["1 / 3개 확인 완료"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["daily.calendar"].exists)
        capture("11-migration-progress")
        XCTAssertTrue(app.buttons["daily.calendar"].waitForExistence(timeout: 10))
        capture("05-migration-complete")
    }

    func testCreateDetailEditFlow() throws {
        let app = makeApp(arguments: ["--ui-record"])
        defer { app.terminate() }
        tap(app.buttons["record.create"], afterCapture: "13-workout")
        tap(app.buttons["diary.next"], afterCapture: "14-create-fitness")
        tap(app.buttons["diary.shoe.ui-test-shoe"])
        tap(app.buttons["diary.next"], afterCapture: "15-create-shoes")
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "diary.style.")).firstMatch)
        tap(app.buttons["diary.next"], afterCapture: "16-create-style")
        tap(app.buttons["diary.next"], afterCapture: "17-create-pain")
        let difficulty = app.otherElements["diary.difficulty"]
        XCTAssertTrue(difficulty.waitForExistence(timeout: 10))
        difficulty.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        tap(app.buttons["diary.next"], afterCapture: "18-create-difficulty")
        let memo = app.textViews["diary.memo"]
        tap(memo)
        memo.typeText("UI flow original")
        app.buttons["완료"].tap()
        tap(app.buttons["diary.save"], afterCapture: "19-create-memo")
        tap(app.buttons["record.edit"], afterCapture: "20-record-detail")
        for _ in 0..<5 { tap(app.buttons["diary.next"]) }
        XCTAssertEqual(app.textViews["diary.memo"].value as? String, "UI flow original")
        tap(app.textViews["diary.memo"])
        app.textViews["diary.memo"].typeText(" updated")
        let expectedUpdatedMemo = try XCTUnwrap(app.textViews["diary.memo"].value as? String)
        XCTAssertNotEqual(expectedUpdatedMemo, "UI flow original")
        XCTAssertTrue(expectedUpdatedMemo.contains("updated"))
        app.buttons["완료"].tap()
        tap(app.buttons["diary.save"], afterCapture: "21-edit-memo")
        XCTAssertTrue(app.buttons["record.edit"].waitForExistence(timeout: 10))
        app.swipeUp()
        XCTAssertTrue(app.staticTexts[expectedUpdatedMemo].waitForExistence(timeout: 10))
        capture("22-record-updated")
    }

    private func makeApp(arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"] + arguments
        app.launch()
        return app
    }

    private func tap(_ element: XCUIElement, afterCapture name: String? = nil) {
        XCTAssertTrue(element.waitForExistence(timeout: 15), "화면 이동 대상 없음: \(element)")
        let hittable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true"), object: element
        )
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: 10), .completed)
        if let name { capture(name) }
        element.tap()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
