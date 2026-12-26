#if targetEnvironment(simulator)
import XCTest

final class HabitRemovalUITests: XCTestCase {
    @MainActor
    func testRemoveCounterAndAction() {
        continueAfterFailure = false
        let app = XCUIApplication()
        let suffix = String(UUID().uuidString.prefix(6))
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 12))
        app.tabBars.buttons["Ещё"].tap()
        for negative in [true, false] {
            let name = (negative ? "Counter" : "Action") + suffix
            app.buttons[negative ? "Вредные привычки" : "Мои действия"].tap()
            let add = app.buttons[negative ? "Добавить привычку" : "addAction"]
            for _ in 0..<12 where !add.isHittable { app.swipeUp() }
            add.tap()
            let field = app.textFields[negative ? "Название" : "actionName"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(name)
            app.navigationBars.buttons["Сохранить"].tap()
            let row = app.staticTexts[name].firstMatch
            for _ in 0..<8 where !row.isHittable { app.swipeUp() }
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            if negative {
                let plus = app.buttons["Добавить случай · \(name)"]
                plus.tap()
                row.tap()
                let removal = app.buttons["Удалить из списка"]
                XCTAssertTrue(removal.waitForExistence(timeout: 5))
                removal.tap()
                app.buttons["Отмена"].firstMatch.tap()
                removal.tap()
                app.buttons["Удалить"].firstMatch.tap()
                XCTAssertTrue(add.waitForExistence(timeout: 5))
                XCTAssertFalse(plus.exists)
            } else {
                row.swipeLeft()
                app.buttons["Удалить"].firstMatch.tap()
                let confirm = app.sheets.buttons["Удалить"].firstMatch
                XCTAssertTrue(confirm.waitForExistence(timeout: 5))
                confirm.tap()
            }
            XCTAssertTrue(row.waitForNonExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }
}
#endif
