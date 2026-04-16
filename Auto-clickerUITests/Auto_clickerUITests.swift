//
//  Auto_clickerUITests.swift
//  Auto-clickerUITests
//
//  Created by XiaoM on 2026/4/16.
//

import XCTest

final class Auto_clickerUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testScriptEditorFlow() throws {
        let app = makeApp()
        app.launch()

        XCTAssertTrue(app.staticTexts["No Scripts"].waitForExistence(timeout: 2))

        app.buttons["New Script"].tap()
        XCTAssertTrue(app.staticTexts["Script 1"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["0 actions"].waitForExistence(timeout: 2))

        let addActionButton = app.buttons["Add Action"]
        XCTAssertTrue(addActionButton.waitForExistence(timeout: 2))
        addActionButton.tap()

        XCTAssertTrue(app.staticTexts["1 action"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Action 1"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Tap at 0.5, 0.5 then wait 0.5s"].waitForExistence(timeout: 2))

        app.segmentedControls.buttons["Hold"].tap()
        XCTAssertTrue(app.staticTexts["Duration (s)"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["End Point"].exists)

        app.segmentedControls.buttons["Drag"].tap()
        XCTAssertTrue(app.staticTexts["End Point"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Interval (s)"].waitForExistence(timeout: 2))
    }

    private func makeApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append("UI_TESTING_IN_MEMORY")
        return app
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            makeApp().launch()
        }
    }
}
