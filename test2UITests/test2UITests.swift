import XCTest

final class RisoraWorkflowTests: XCTestCase {
    @MainActor
    func testActionAndWrittenReviewSurviveRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["Мои действия"].tap()
        let add = app.buttons["addAction"]
        for _ in 0..<12 where !add.isHittable { app.swipeUp() }
        XCTAssertTrue(add.isHittable)
        add.tap()
        let name = "Проверка " + String(UUID().uuidString.prefix(6))
        let field = app.textFields["actionName"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText(name)
        app.navigationBars.buttons["Сохранить"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        let mark = app.buttons["\(name): добавить выполнение"]
        XCTAssertTrue(mark.exists)
        mark.tap()
        app.tabBars.buttons["Сегодня"].tap()
        app.buttons["voiceReview"].tap()
        let text = app.textViews["reviewText"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.tap(); text.typeText("Небольшой шаг сегодня. " + name)
        app.navigationBars.buttons["Сохранить"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["Дневник"].tap()
        XCTAssertTrue(app.staticTexts["Небольшой шаг сегодня. " + name].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Saved review after relaunch"
        screenshot.lifetime = .keepAlways
        self.add(screenshot)
    }
    @MainActor
    func testAppleCalendarCanBeConnected() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["План недели и календарь"].tap()
        let connect = app.buttons["connectCalendar"]
        if connect.waitForExistence(timeout: 3) {
            connect.tap()
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let fullAccess = springboard.alerts.buttons.matching(NSPredicate(format:
                "label CONTAINS[c] 'Full Access' OR label CONTAINS[c] 'полный доступ'")).firstMatch
            if fullAccess.waitForExistence(timeout: 5) { fullAccess.tap() }
        }
        XCTAssertTrue(app.buttons["Выбрать календари"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Событие — это план. Выполнение отмечай отдельно в действиях."].exists)
        app.buttons["Выбрать календари"].tap()
        XCTAssertTrue(app.navigationBars["Мои календари"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Готово"].tap()
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Weekly plan connected to Apple Calendar"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testCreateCalendarEventAndLinkItToAnAction() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let name = "Тест календаря " + String(UUID().uuidString.prefix(6))
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["Мои действия"].tap()
        let add = app.buttons["addAction"]
        for _ in 0..<12 where !add.isHittable { app.swipeUp() }
        add.tap()
        let field = app.textFields["actionName"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText(name)
        app.navigationBars.buttons["Сохранить"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["План недели и календарь"].tap()
        XCTAssertTrue(app.buttons["Запланировать действие"].waitForExistence(timeout: 5))
        app.buttons["Запланировать действие"].tap()
        let action = app.buttons[name]
        for _ in 0..<12 where !action.isHittable { app.swipeUp() }
        action.tap()
        app.buttons["Создать событие в Календаре"].tap()
        let save = app.navigationBars.buttons.matching(NSPredicate(format: "label == 'Add' OR label == 'Добавить'")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        let linked = app.descendants(matching: .any).matching(NSPredicate(format:
            "identifier == 'linkedCalendarEvent' AND label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(linked.waitForExistence(timeout: 10))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Event saved in Apple Calendar and linked to action"
        screenshot.lifetime = .keepAlways
        self.add(screenshot)
    }

}

#if targetEnvironment(simulator)
final class SessionCommentUITests: XCTestCase {
    @MainActor
    func testCommentWithoutMicCanBeSavedAndQuestionResolved() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let name = "Практика " + String(UUID().uuidString.prefix(5))
        app.resetAuthorizationStatus(for: .microphone)
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Ещё"].waitForExistence(timeout: 20))
        app.tabBars.buttons["Ещё"].tap()
        app.buttons["Мои действия"].tap()
        let add = app.buttons["addAction"]
        for _ in 0..<12 where !add.isHittable { app.swipeUp() }
        add.tap()
        let field = app.textFields["actionName"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        app.navigationBars.buttons["Сохранить"].tap()
        let mark = app.buttons["\(name): добавить выполнение"]
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
        mark.tap()
        let mic = app.buttons["Комментарий голосом · \(name)"]
        XCTAssertTrue(mic.waitForExistence(timeout: 5))
        mic.tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = system.alerts.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Allow' AND label CONTAINS[c] 'Don' OR label CONTAINS[c] 'Не разрешать'")).firstMatch
        XCTAssertTrue(deny.waitForExistence(timeout: 8))
        deny.tap()
        let text = app.textViews["reviewText"]
        XCTAssertTrue(text.waitForExistence(timeout: 6))
        text.tap()
        text.typeText("Понял mutex. Пока не понял очереди.")
        app.navigationBars.buttons["Сохранить"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["12 недель"].waitForExistence(timeout: 10))
        app.tabBars.buttons["12 недель"].tap()
        app.buttons["weekReport"].tap()
        let resolved = app.buttons["Вопрос решён"].firstMatch
        for _ in 0..<6 where !resolved.isHittable { app.swipeUp() }
        XCTAssertTrue(resolved.waitForExistence(timeout: 5))
        resolved.tap()
        let reopen = app.buttons["Вернуть в открытые"].firstMatch
        XCTAssertTrue(reopen.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["cycleReport"].tap()
        for _ in 0..<8 where !reopen.isHittable { app.swipeUp() }
        XCTAssertTrue(reopen.waitForExistence(timeout: 5))
    }
}
#endif
