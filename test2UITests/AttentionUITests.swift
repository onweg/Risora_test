#if targetEnvironment(simulator)
import XCTest

final class AttentionUITests: XCTestCase {
    @MainActor
    func testScreenTimeHasNoManualTimer() {
        continueAfterFailure = false
        let app = XCUIApplication()
        func openUsage() {
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 12))
            app.tabBars.buttons["Ещё"].tap()
            app.buttons["Экранное время"].tap()
        }
        openUsage()
        func checkControls() {
            XCTAssertTrue(app.buttons["Как считать время"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Старт"].exists)
            XCTAssertFalse(app.buttons["Стоп"].exists)
            XCTAssertFalse(app.staticTexts["Таймер сайта"].exists)
        }
        checkControls()
        app.terminate()
        openUsage()
        checkControls()
    }

    @MainActor
    func testYouTubeTrackingSwitch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 12))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["Экранное время"].tap()
        let toggle = app.switches["Отслеживать время"].firstMatch
        func openYouTube() {
            let youtube = app.buttons.matching(NSPredicate(format: "label == 'YouTube' OR label BEGINSWITH 'YouTube,'")).firstMatch
            for _ in 0..<4 where !youtube.exists || !youtube.isHittable { app.swipeDown() }
            for _ in 0..<8 where !youtube.exists || !youtube.isHittable { app.swipeUp() }
            XCTAssertTrue(youtube.isHittable)
            youtube.tap()
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        }
        func switchAndReopen(expected: String) {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            XCTAssertEqual(toggle.value as? String, expected)
            app.navigationBars.buttons["Сохранить"].tap()
            XCTAssertTrue(toggle.waitForNonExistence(timeout: 5))
            openYouTube()
            XCTAssertEqual(toggle.value as? String, expected)
        }
        openYouTube()
        if toggle.value as? String == "0" { switchAndReopen(expected: "1") }
        switchAndReopen(expected: "0")
        switchAndReopen(expected: "1")
    }

    @MainActor
    func testTrackingControls() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 12))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["Вредные привычки"].tap()
        let add = app.buttons["Добавить привычку"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        for _ in 0..<4 where !add.isHittable { app.swipeUp() }
        add.tap()
        let field = app.textFields["Название"]
        let name = "Тест " + String(UUID().uuidString.prefix(4))
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        app.navigationBars.buttons["Сохранить"].tap()
        let plus = app.buttons["Добавить случай · \(name)"]
        XCTAssertTrue(plus.waitForExistence(timeout: 6))
        plus.tap()
        let undo = app.buttons["Убрать случай · \(name)"]
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertFalse(undo.isEnabled)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Экранное время"].tap()
        let addSource = app.buttons["Добавить приложение или сайт"]
        XCTAssertTrue(addSource.waitForExistence(timeout: 5))
        for _ in 0..<5 where !addSource.isHittable { app.swipeUp() }
        addSource.tap()
        app.buttons["Сайт"].tap()
        let domain = app.textFields["Например, youtube.com"]
        XCTAssertTrue(domain.waitForExistence(timeout: 5))
        domain.tap()
        domain.typeText("example-\(UUID().uuidString.prefix(4)).com")
        let toggle = app.switches["Указать итог за день"].firstMatch
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.50)).tap()
        let minutes = app.textFields["Минуты за день"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        minutes.tap()
        minutes.typeText("75")
        app.navigationBars.buttons["Сохранить"].tap()
        let stats = app.buttons["Статистика"]
        for _ in 0..<4 where !stats.isHittable { app.swipeDown() }
        stats.tap()
        XCTAssertTrue(app.buttons["Месяц"].waitForExistence(timeout: 5))
        app.buttons["Месяц"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "1 ч 15 мин", "1 ч 15 мин")).firstMatch.waitForExistence(timeout: 5))
    }
}
#endif
