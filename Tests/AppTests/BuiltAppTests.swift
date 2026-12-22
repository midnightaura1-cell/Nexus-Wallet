import XCTest

/// Checks settings that only exist in the built app.
final class BuiltAppTests: XCTestCase {
    func testDoesNotWeakenAppTransportSecurity() {
        XCTAssertNil(Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity"))
    }

    #if os(iOS)
    func testExplainsFaceIDUse() {
        // iOS terminates an app that uses Face ID without this text.
        XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: "NSFaceIDUsageDescription"))
    }
    #endif
}
