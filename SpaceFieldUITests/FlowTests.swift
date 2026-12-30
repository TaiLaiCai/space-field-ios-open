import XCTest

final class FlowTests: XCTestCase {
    @MainActor
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-testLibrary", UUID().uuidString]
        app.launch()
        return app
    }

    @MainActor
    private func tap(_ id: String, in app: XCUIApplication) {
        let control = app.buttons[id].firstMatch
        for _ in 0..<5 {
            if control.waitForExistence(timeout: 1), control.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(control.isHittable, "无法触达 \(id)")
        control.tap()
    }

    @MainActor
    private func type(_ text: String, into id: String, in app: XCUIApplication) {
        let field = app.textFields[id].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText(text)
    }

    @MainActor
    func testCreateWalkCheckReopenAndDelete() throws {
        let app = launch()
        tap("new-home", in: app)
        XCTAssertFalse(app.buttons["save-home"].isEnabled)
        type("A1", into: "home-name", in: app)
        type("90", into: "heading", in: app)
        tap("save-home", in: app)
        XCTAssertTrue(app.staticTexts["home-bearing"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["home-bearing"].label.contains("东"))
        tap("sector-4", in: app)
        type("B2", into: "spot-name", in: app)
        tap("save-spot", in: app)
        app.swipeDown()
        tap("start-walk", in: app)
        tap("answer-yes", in: app)
        tap("next", in: app)
        tap("answer-no", in: app)
        tap("early-report", in: app)
        XCTAssertTrue(app.staticTexts["missing-answers"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["missing-answers"].label.contains("2"))
        tap("action-light", in: app)
        XCTAssertTrue(app.staticTexts["action-count"].label.contains("已完成 1"))
        app.terminate()
        app.launch()
        tap("home-card", in: app)
        tap("report", in: app)
        XCTAssertTrue(app.staticTexts["action-count"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["action-count"].label.contains("已完成 1"))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("delete-home", in: app)
        app.buttons["确认删除"].tap()
        XCTAssertTrue(app.buttons["new-home"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home-card"].exists)
    }

    @MainActor
    func testMissingHeadingAndNoSpotsProduceNoActions() throws {
        let app = launch()
        tap("new-home", in: app)
        type("B", into: "home-name", in: app)
        tap("save-home", in: app)
        tap("report", in: app)
        XCTAssertTrue(app.staticTexts["no-actions"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["未填写朝向，无法划分八向。"].exists)
    }

    @MainActor
    func testSampleIsExplicitRemovableAndRepeatable() throws {
        let app = launch()
        tap("add-sample", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '示例 · '"))
            .firstMatch.waitForExistence(timeout: 4))
        tap("delete-home", in: app)
        app.buttons["确认删除"].tap()
        tap("add-sample", in: app)
        XCTAssertTrue(app.buttons["start-walk"].waitForExistence(timeout: 4))
    }
}
