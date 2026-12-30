import XCTest
@testable import MultiviewCore

@MainActor
final class HoldSessionTests: XCTestCase {
    func test_begin_isHeldUntilRelease() {
        let session = HoldSession()
        let token = session.begin()
        XCTAssertTrue(session.isHeld(token))
        session.release()
        XCTAssertFalse(session.isHeld(token))
    }

    func test_oldToken_staysReleased_afterNewBegin() {
        let session = HoldSession()
        let old = session.begin()
        session.release()
        let new = session.begin()
        XCTAssertFalse(session.isHeld(old))
        XCTAssertTrue(session.isHeld(new))
    }

    func test_releaseWithoutBegin_isHarmless() {
        let session = HoldSession()
        session.release()
        XCTAssertTrue(session.isHeld(session.begin()))
    }
}
