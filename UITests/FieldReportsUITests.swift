import XCTest

final class FieldReportsUITests: XCTestCase {
    func testReportsListAndSensorGraph() {
        for appearance in ["dark", "light"] {
            let app = XCUIApplication()
            app.launchArguments = ["-field-reports-qa"]
            if appearance == "light" { app.launchArguments.append("-field-reports-light-qa") }
            app.launch()
            let session = app.buttons["field-report-open-sensors_123_0.csv"]
            XCTAssertTrue(session.waitForExistence(timeout: 5))
            session.tap()
            XCTAssertTrue(app.staticTexts["SESSION HISTORY"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Objects · Garage"].exists)
            XCTAssertTrue(app.staticTexts["sensors_123_0.csv"].exists)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "Field Reports Sensor Watch \(appearance)"; shot.lifetime = .keepAlways; add(shot)
            for _ in 0..<8 where !app.buttons["field-report-export"].isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["field-report-export"].waitForExistence(timeout: 3))
            app.terminate()
        }
    }

    func testOtherReportScreensAndLargeText() {
        for appearance in ["dark", "light"] {
          for kind in ["power", "uhf", "varta"] {
            let app = XCUIApplication()
            app.launchArguments = ["-field-reports-qa", "-field-reports-large-qa"]
            if appearance == "light" { app.launchArguments.append("-field-reports-light-qa") }
            app.launch()
            let session = app.buttons["field-report-open-\(kind)_123_0.csv"]
            for _ in 0..<5 where !session.isHittable { app.swipeUp() }
            XCTAssertTrue(session.waitForExistence(timeout: 5)); session.tap()
            XCTAssertTrue(app.navigationBars["Session report"].waitForExistence(timeout: 5))
            if kind == "varta" {
                XCTAssertTrue(app.staticTexts["observation"].waitForExistence(timeout: 3))
                XCTAssertFalse(app.staticTexts["observations"].exists)
            }
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "Field Reports \(kind) \(appearance) large text"; shot.lifetime = .keepAlways; add(shot)
            for _ in 0..<8 where !app.buttons["field-report-export"].isHittable { app.swipeUp() }
            XCTAssertTrue(app.buttons["field-report-export"].isHittable)
            app.terminate()
          }
        }
    }
}
