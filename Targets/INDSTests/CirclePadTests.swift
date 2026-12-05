import XCTest
@testable import eNDS

/// 3DS on-screen Circle Pad: stick maths and old saved layouts.
final class CirclePadTests: XCTestCase {
    private func vec(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        INDSVirtualJoystickView.analogVector(offset: CGPoint(x: x, y: y), travel: 100, deadZone: 0.1)
    }

    func testDeadZoneIsZero() {
        XCTAssertEqual(vec(5, -5), .zero)
        XCTAssertEqual(vec(0, 0), .zero)
    }

    func testSaturatesAtTravelAndPointsUp() {
        let up = vec(0, -400)          // far above the centre (view y is down)
        XCTAssertEqual(up.x, 0, accuracy: 1e-6)
        XCTAssertEqual(up.y, 1, accuracy: 1e-6)
        let diag = vec(300, 300)       // down-right, saturated on the unit circle
        XCTAssertEqual(hypot(diag.x, diag.y), 1, accuracy: 1e-6)
        XCTAssertGreaterThan(diag.x, 0)
        XCTAssertLessThan(diag.y, 0)
    }

    func testRampIsContinuousAcrossDeadZone() {
        XCTAssertEqual(vec(10.001, 0).x, 0, accuracy: 0.01)   // just past the dead zone: ~0
        XCTAssertEqual(vec(55, 0).x, 0.5, accuracy: 1e-6)     // halfway between edge and travel
    }

    func testLayoutSavedBeforeCirclePadDecodesWithHiddenPlaceholder() throws {
        // A layout JSON as written by builds before `circlePad` existed.
        let old = INDSControllerLayout(buttons: INDSControllerButtonID.allCases
            .filter { $0 != .circlePad }
            .map { INDSButtonLayoutEntry(id: $0, normalizedX: 0.2, normalizedY: 0.8) })
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json["buttons"] = (json["buttons"] as! [[String: Any]]).filter { $0["id"] as? String != "circlePad" }
        let decoded = try JSONDecoder().decode(INDSControllerLayout.self,
                                               from: JSONSerialization.data(withJSONObject: json))
        let pad = try XCTUnwrap(decoded.entry(for: .circlePad))
        XCTAssertFalse(pad.isVisible)                       // the placeholder `NDSControllerView` swaps for the default
        XCTAssertEqual(pad.normalizedX, 0.5)
        XCTAssertEqual(pad.normalizedY, 0.5)
        XCTAssertEqual(decoded.entry(for: .a)?.normalizedX, 0.2)
    }

    func testDefaultCirclePadOverlapsNoDrawnControl() {
        for size in [CGSize(width: 375, height: 560), CGSize(width: 393, height: 700),
                     CGSize(width: 700, height: 340), CGSize(width: 812, height: 360)] {
            let layout = size.height >= size.width
                ? INDSCustomControllerLayout.defaultPortrait(containerSize: size)
                : INDSCustomControllerLayout.defaultLandscape(containerSize: size)
            let pad = layout.entry(for: .circlePad)!.clampedFrame(in: size)
            for e in layout.buttons where e.isVisible && !e.id.isHUDChrome && e.id != .circlePad {
                XCTAssertFalse(pad.intersects(e.clampedFrame(in: size)), "\(e.id) in \(size)")
            }
        }
    }

    /// 3DS portrait default: pills, Circle Pad, SELECT/START and the rest share the band, touching nothing.
    func testThreeDSPortraitDefaultHasNoOverlapIncludingPills() {
        let face: Set<INDSControllerButtonID> = [.a, .b, .x, .y]   // the diamond overlaps by design
        for size in [CGSize(width: 375, height: 560), CGSize(width: 390, height: 700),
                     CGSize(width: 430, height: 800), CGSize(width: 768, height: 900)] {
            let layout = INDSCustomControllerLayout.defaultPortrait(containerSize: size, threeDS: true)
            let drawn = layout.buttons.filter { $0.isVisible }
            XCTAssertTrue(Set(drawn.map(\.id)).isSuperset(of: [.layout, .menu, .fastForward, .circlePad, .select, .start]))
            for (i, a) in drawn.enumerated() {
                let fa = a.clampedFrame(in: size)
                for b in drawn[(i + 1)...] where !(face.contains(a.id) && face.contains(b.id)) {
                    XCTAssertFalse(fa.intersects(b.clampedFrame(in: size)), "\(a.id) vs \(b.id) in \(size)")
                }
            }
        }
    }

    /// The DS default must not change.
    func testDSPortraitDefaultUnchangedByThreeDSFlagDefault() {
        let size = CGSize(width: 390, height: 700)
        XCTAssertEqual(INDSCustomControllerLayout.defaultPortrait(containerSize: size),
                       INDSCustomControllerLayout.defaultPortrait(containerSize: size, threeDS: false))
        XCTAssertNotEqual(INDSCustomControllerLayout.defaultPortrait(containerSize: size),
                          INDSCustomControllerLayout.defaultPortrait(containerSize: size, threeDS: true))
    }
}
