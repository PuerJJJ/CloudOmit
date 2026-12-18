import XCTest
@testable import CloudOmitCore

final class DecisionTests: XCTestCase {
    func testNewEventAndRepairRequireAuthority() {
        var state = AutomationContext()
        state.armed = true
        state.eligible = true
        state.created = true
        state.currentID = "new"
        XCTAssertEqual(state.decision, .review)
        state.baselineReady = true
        XCTAssertEqual(state.decision, .exclude)
        state.seenBefore = true
        XCTAssertEqual(state.decision, .review)
        state.ownedID = "old"
        XCTAssertEqual(state.decision, .review)
        state.ownedID = "new"
        XCTAssertEqual(state.decision, .repair)
        state.exempt = true
        XCTAssertEqual(state.decision, .skip)
        state.exempt = false
        state.armed = false
        XCTAssertEqual(state.decision, .review)
        state.excluded = true
        XCTAssertEqual(state.decision, .skip)
    }

    func testUntrustedEventAndUserChoice() {
        var state = AutomationContext()
        state.armed = true
        state.baselineReady = true
        state.eligible = true
        state.currentID = "local"
        XCTAssertEqual(state.decision, .review)
        state.created = true
        state.exempt = true
        XCTAssertEqual(state.decision, .skip)
        state.exempt = false
        state.eligible = false
        XCTAssertEqual(state.decision, .review)
    }

    func testPathBoundaries() {
        let root = URL(fileURLWithPath: "/projects/a")
        XCTAssertTrue(Containment.child(root.appendingPathComponent("node_modules"), of: root))
        XCTAssertFalse(Containment.child(root, of: root))
        XCTAssertFalse(Containment.child(URL(fileURLWithPath: "/projects/ab/cache"), of: root))
        XCTAssertFalse(Containment.child(root.appendingPathComponent("../secrets"), of: root))
        let nested = root.appendingPathComponent("node_modules/one")
        XCTAssertEqual(Containment.outermost([nested, root, root]), [root])
    }
}
