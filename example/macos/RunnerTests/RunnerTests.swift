import FlutterMacOS
import Cocoa
import XCTest

@testable import appcheck_kit

class RunnerTests: XCTestCase {
  func testSchemeNormalisation() {
    XCTAssertEqual(AppCheckPlugin.schemeURL("fb")?.absoluteString, "fb://")
    XCTAssertEqual(AppCheckPlugin.schemeURL("fb:")?.absoluteString, "fb://")
    XCTAssertEqual(AppCheckPlugin.schemeURL("fb://profile")?.absoluteString, "fb://profile")
    XCTAssertNil(AppCheckPlugin.schemeURL("  "))
  }

  func testReceiptEnvironment() {
    XCTAssertEqual(ReceiptEnvironment.detect(receiptName: "sandboxReceipt", receiptExists: true, hasProvisioningProfile: false), .testFlight)
    XCTAssertEqual(ReceiptEnvironment.detect(receiptName: "sandboxReceipt", receiptExists: false, hasProvisioningProfile: true), .debug)
    XCTAssertEqual(ReceiptEnvironment.detect(receiptName: "receipt", receiptExists: true, hasProvisioningProfile: false), .appStore)
  }

  func testPlayMethodsAreUnsupported() {
    XCTAssertThrowsError(try AppCheckPlugin().playSimulate(simulation: nil)) { error in
      XCTAssertEqual((error as? PigeonError)?.code, "UNSUPPORTED")
    }
  }
}
