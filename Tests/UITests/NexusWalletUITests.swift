import XCTest

/// Runs on iOS and macOS with an empty in-memory database and no network, so
/// every screen is seen in its empty or error state.
@MainActor
final class NexusWalletUITests: XCTestCase {
    private let address = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"

    // MARK: Navigation

    func testEveryPageOpens() {
        let app = launchApp()
        for page in ["Wallet", "Activity", "Settings", "Dashboard"] {
            open(page, in: app)
            assertTitle(page, in: app)
        }
    }

    func testEveryTransactionScreenOpens() {
        let app = launchApp()
        for flow in ["Receive", "Send", "Swap", "Buy", "Sell"] {
            openFlow(flow, in: app)
            assertTitle(flow, in: app)
            closeSheet(in: app)
        }
    }

    func testEverySettingsPageOpens() {
        let app = launchApp()
        for page in ["Security", "Network", "Privacy", "Application"] {
            open("Settings", in: app)
            press(element("settings-\(page)", in: app))
            assertTitle(page, in: app)
            goBack(in: app)
        }
    }

    func testUnconnectedAssetsShowNoBalance() {
        let app = launchApp()
        open("Wallet", in: app)
        for symbol in ["ETH", "SOL", "ATOM"] {
            press(element("asset-\(symbol)", in: app))
            XCTAssertTrue(element("notice", in: app).waitForExistence(timeout: 10), symbol)
            #if os(iOS)
            goBack(in: app)
            #endif
        }
    }

    // MARK: Empty and error states

    func testEmptyWalletShowsNoTotal() {
        let app = launchApp()
        XCTAssertTrue(app.buttons["Add Address"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(element("total-value", in: app).exists)
    }

    func testMissingConnectionIsExplained() {
        let app = launchApp()
        addAddress(in: app)
        open("Dashboard", in: app)
        XCTAssertTrue(app.buttons["Try Again"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(element("total-value", in: app).exists)
    }

    // MARK: Validation

    func testAddedAddressCanBeReceivedTo() {
        let app = launchApp()
        addAddress(in: app)
        // A row is one element that contains the label, and the Mac has it as the value.
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Savings' OR value CONTAINS 'Savings'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        open("Dashboard", in: app)
        openFlow("Receive", in: app)
        XCTAssertTrue(element("receive-address", in: app).waitForExistence(timeout: 10))
    }

    func testRejectsInvalidAddress() {
        let app = launchApp()
        openAddAddress(in: app)
        type("not-an-address", into: "address-field", in: app)
        press(element("save-address", in: app))
        XCTAssertTrue(element("address-field-error", in: app).waitForExistence(timeout: 10))
    }

    func testSendValidatesFields() {
        let app = launchApp()
        openFlow("Send", in: app)
        press(element("review", in: app))
        XCTAssertTrue(element("send-recipient-error", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("send-amount-error", in: app).exists)
        XCTAssertFalse(element("submit", in: app).exists)
    }

    func testReviewCannotBeSubmitted() {
        let app = launchApp()
        openFlow("Buy", in: app)
        type("100", into: "trade-amount", in: app)
        press(element("review", in: app))
        let submit = element("submit", in: app)
        XCTAssertTrue(submit.waitForExistence(timeout: 10))
        XCTAssertFalse(submit.isEnabled)
    }

    func testBackendNeedsASecureAddress() {
        let app = launchApp()
        open("Settings", in: app)
        press(element("settings-Network", in: app))
        press(element("connect-backend", in: app))
        type("http://example.com", into: "backend-address", in: app)
        type("token", into: "backend-token", in: app)
        press(element("save-backend", in: app))
        XCTAssertTrue(element("backend-token-error", in: app).waitForExistence(timeout: 10))
    }

    // MARK: Own wallet

    func testCreatedWalletHasAnAddress() {
        let app = launchApp()
        open("Wallet", in: app)
        press(element("asset-BTC", in: app))
        press(element("create-wallet", in: app))
        XCTAssertTrue(element("phrase-word", in: app).waitForExistence(timeout: 10))
        let save = element("save-wallet", in: app)
        XCTAssertFalse(save.isEnabled)
        let toggle = element("phrase-written", in: app)
        #if os(iOS)
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        for _ in 0..<4 where !save.isHittable { app.swipeUp() }
        #else
        press(toggle)
        #endif
        XCTAssertTrue(save.isEnabled)
        press(save)

        // The address is there at once, and Receive offers it.
        let shown = element("wallet-address", in: app)
        XCTAssertTrue(shown.waitForExistence(timeout: 10))
        let address = text(of: shown)
        XCTAssertTrue(address.hasPrefix("tb1q"), address)
        #if os(iOS)
        open("Dashboard", in: app)
        #endif
        openFlow("Receive", in: app)
        let received = element("receive-address", in: app)
        XCTAssertTrue(received.waitForExistence(timeout: 10))
        XCTAssertEqual(text(of: received), address)
    }

    // MARK: Accessibility and layout

    func testPagesPassAccessibilityAudit() throws {
        let app = launchApp()
        // On iOS the audit doubts the text size of anything in a lazy grid, which does
        // scale: testTextGrowsWithTheTextSize measures it instead.
        #if os(iOS)
        let audits = XCUIAccessibilityAuditType.all.subtracting(.dynamicType)
        #else
        let audits = XCUIAccessibilityAuditType.all
        #endif
        for page in ["Dashboard", "Wallet", "Activity", "Settings"] {
            open(page, in: app)
            assertTitle(page, in: app)
            continueAfterFailure = true // Report every issue, not just the first.
            try app.performAccessibilityAudit(for: audits) { issue in
                guard let element = issue.element else { return false }
                #if os(iOS)
                // iOS draws the tab bar itself, over whatever scrolls behind it.
                return issue.auditType == .contrast && app.tabBars.firstMatch.frame.intersects(element.frame)
                #else
                switch issue.auditType {
                // Containers that only arrange labelled content.
                case .sufficientElementDescription: return [.group, .other, .outline].contains(element.elementType)
                // The sidebar's text and the window's buttons are drawn by macOS.
                case .contrast: return element.identifier.hasPrefix("page-")
                // The third button is Zoom or Full Screen, depending on the window.
                case .parentChild: return app.windows.firstMatch.buttons
                    .matching(NSPredicate(format: "identifier BEGINSWITH '_XCUI:'")).allElementsBoundByIndex
                    .contains { $0.frame.intersects(element.frame) }
                default: return false
                }
                #endif
            }
            continueAfterFailure = false
        }
    }

    #if os(iOS)
    func testLargestTextStillWorks() {
        let app = launchApp(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openFlow("Buy", in: app)
        XCTAssertTrue(element("trade-amount", in: app).waitForExistence(timeout: 10))
    }

    func testTextGrowsWithTheTextSize() {
        let identifiers = ["action-Swap", "action-Buy", "asset-ETH", "asset-SOL", "asset-ATOM"]
        func heights(_ size: String) -> [CGFloat] {
            let app = launchApp(["-UIPreferredContentSizeCategoryName", size])
            XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
            return identifiers.map { identifier in
                let item = element(identifier, in: app)
                for _ in 0..<8 where !(item.exists && item.isHittable) { app.swipeUp() }
                return item.frame.height
            }
        }
        let standard = heights("UICTContentSizeCategoryL")
        let largest = heights("UICTContentSizeCategoryAccessibilityXXXL")
        for (index, identifier) in identifiers.enumerated() {
            XCTAssertGreaterThan(largest[index], standard[index] * 1.2, identifier)
        }
    }

    func testLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launchApp()
        open("Wallet", in: app)
        XCTAssertTrue(element("asset-BTC", in: app).waitForExistence(timeout: 10))
    }
    #endif

    // MARK: Helpers

    private func launchApp(_ arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-NexusOffline"] + arguments // AppLaunch.offlineArgument
        app.launch()
        return app
    }

    private func open(_ page: String, in app: XCUIApplication) {
        #if os(macOS)
        press(element("page-\(page)", in: app))
        #else
        press(app.tabBars.buttons[page].firstMatch)
        #endif
    }

    private func openFlow(_ flow: String, in app: XCUIApplication) {
        #if os(macOS)
        press(element("page-\(flow)", in: app))
        #else
        let button = element("action-\(flow)", in: app)
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 10))
        // With large text the buttons start below the screen, and are created on scrolling.
        for _ in 0..<8 where !(button.exists && button.isHittable) { app.swipeUp() }
        press(button)
        #endif
    }

    private func closeSheet(in app: XCUIApplication) {
        #if os(iOS)
        press(element("close-sheet", in: app))
        #endif
    }

    private func goBack(in app: XCUIApplication) {
        #if os(iOS)
        press(app.navigationBars.buttons.firstMatch)
        #else
        // Leaving and reopening a page resets it.
        open("Dashboard", in: app)
        #endif
    }

    private func assertTitle(_ title: String, in app: XCUIApplication) {
        #if os(iOS)
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "Missing page \(title)")
        #else
        let window = app.windows.matching(NSPredicate(format: "title == %@", title)).firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10), "Missing page \(title)")
        #endif
    }

    private func openAddAddress(in app: XCUIApplication) {
        open("Wallet", in: app)
        press(element("asset-BTC", in: app))
        press(element("add-address", in: app))
    }

    private func addAddress(in app: XCUIApplication) {
        openAddAddress(in: app)
        type(address, into: "address-field", in: app)
        type("Savings", into: "label-field", in: app)
        press(element("save-address", in: app))
        XCTAssertTrue(element("save-address", in: app).waitForNonExistence(timeout: 10))
    }

    private func type(_ text: String, into identifier: String, in app: XCUIApplication) {
        let field = element(identifier, in: app)
        press(field)
        field.typeText(text)
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// The Mac has text as the value, iOS as the label.
    private func text(of element: XCUIElement) -> String {
        element.label.isEmpty ? element.value as? String ?? "" : element.label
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
