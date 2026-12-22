import XCTest

/// Runs on iOS and macOS with an empty in-memory database and no network.
@MainActor
final class NexusWalletUITests: XCTestCase {
    private func launchApp() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-NexusOffline"] // AppLaunch.offlineArgument
        app.launch()
        return app
    }

    func testOverviewExplainsMissingConnection() {
        let app = launchApp()
        XCTAssertTrue(app.buttons["Try Again"].firstMatch.waitForExistence(timeout: 10))
    }

    func testAddAddress() {
        let app = launchApp()
        openWatchlist(in: app)

        press(element("add-address", in: app))
        let addressField = element("address-field", in: app)
        press(addressField)
        addressField.typeText("tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx")
        let labelField = element("label-field", in: app)
        press(labelField)
        labelField.typeText("Savings")
        press(element("save-address", in: app))

        XCTAssertTrue(app.staticTexts["Savings"].firstMatch.waitForExistence(timeout: 10))
    }

    func testRejectsInvalidAddress() {
        let app = launchApp()
        openWatchlist(in: app)

        press(element("add-address", in: app))
        let addressField = element("address-field", in: app)
        press(addressField)
        addressField.typeText("not-an-address")
        press(element("save-address", in: app))

        XCTAssertTrue(element("error-message", in: app).waitForExistence(timeout: 10))
    }

    private func openWatchlist(in app: XCUIApplication) {
        #if os(macOS)
        press(element("section-Watchlist", in: app))
        #else
        press(app.buttons["Watchlist"].firstMatch)
        #endif
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func press(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Missing \(element)", file: file, line: line)
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }
}
