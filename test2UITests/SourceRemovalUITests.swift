#if targetEnvironment(simulator)
import XCTest

final class SourceRemovalUITests: XCTestCase {
    @MainActor
    func testRemoveFromEditorAndCancelFirst() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let name = "Check" + String(UUID().uuidString.prefix(5))
        func openUsage() {
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 10))
            app.tabBars.buttons["Ещё"].tap()
            app.buttons["Экранное время"].tap()
        }
        openUsage()
        let add = app.buttons["Добавить приложение или сайт"]
        for _ in 0..<6 where !add.isHittable { app.swipeUp() }
        add.tap()
        let field = app.textFields["Название приложения"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        let total = app.switches["Указать итог за день"].firstMatch
        total.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let minutes = app.textFields["Минуты за день"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        minutes.tap()
        minutes.typeText("15")
        app.navigationBars.buttons["Сохранить"].tap()
        let entry = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", name)).firstMatch
        for _ in 0..<6 where !entry.isHittable { app.swipeUp() }
        entry.tap()
        let remove = app.buttons["Удалить из списка"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        XCTAssertEqual(minutes.value as? String, "15")
        XCTAssertFalse(app.buttons["Удалить замеры за этот день"].exists)
        for _ in 0..<3 where !remove.isHittable { app.swipeUp() }
        remove.tap()
        app.buttons["Отмена"].firstMatch.tap()
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        app.buttons["Удалить"].firstMatch.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertFalse(entry.exists)
        app.terminate()
        openUsage()
        for _ in 0..<6 where !add.isHittable { app.swipeUp() }
        XCTAssertTrue(add.isHittable)
        XCTAssertFalse(entry.exists)
    }
}
#endif
