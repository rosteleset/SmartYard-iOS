import XCTest
@testable import BluetoothAccess

final class BluetoothTests: XCTestCase {
    func testServerContract() throws {
        let payload = Data(#"{"code":200,"data":[{"key":"first"},{"key":"second"}]}"#.utf8)
        XCTAssertEqual(try BluetoothKeysResponse.keys(status: 200, data: payload), ["first", "second"])
        XCTAssertEqual(try BluetoothKeysResponse.keys(status: 204, data: Data()), [])
        XCTAssertEqual(try BluetoothKeysResponse.keys(status: 200, data: Data(#"{"data":[]}"#.utf8)), [])
    }

    func testFailuresAreNotAnEmptyKeyList() {
        for status in [401, 403, 404, 410, 422, 424] {
            XCTAssertThrowsError(try BluetoothKeysResponse.keys(status: status, data: Data())) {
                XCTAssertEqual($0 as? BluetoothKeysResponse.Failure, .accessDenied)
            }
        }
        for response in ["{}", "null", #"{"data":[{"key":" "}]}"#, #"{"code":500,"data":[]}"#] {
            XCTAssertThrowsError(try BluetoothKeysResponse.keys(status: 200, data: Data(response.utf8)))
        }
        XCTAssertThrowsError(try BluetoothKeysResponse.keys(status: 500, data: Data()))
    }
}
