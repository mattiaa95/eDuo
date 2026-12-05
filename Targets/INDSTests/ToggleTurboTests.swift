import XCTest
@testable import eNDS

/// «Toggle (tap to hold)» latch and rapid fire on touch-driven buttons.
final class ToggleTurboTests: XCTestCase {

    // MARK: - Toggle latch

    func testTapLatchesAndSecondTapReleases() {
        var latch = INDSToggleLatch()
        let toggles: Set<INDSButton> = [.A]
        XCTAssertEqual(latch.update(touching: [.A], toggles: toggles), [.A])   // finger down: latched
        XCTAssertEqual(latch.update(touching: [], toggles: toggles), [.A])     // finger up: stays down
        XCTAssertEqual(latch.update(touching: [.A], toggles: toggles), [])     // second tap: let go
        XCTAssertEqual(latch.update(touching: [], toggles: toggles), [])
    }

    func testNonToggleButtonsFollowTheFingerAndMixWithLatches() {
        var latch = INDSToggleLatch()
        let toggles: Set<INDSButton> = [.A]
        _ = latch.update(touching: [.A], toggles: toggles)
        XCTAssertEqual(latch.update(touching: [.A, .B], toggles: toggles), [.A, .B])
        XCTAssertEqual(latch.update(touching: [], toggles: toggles), [.A])
    }

    func testHeldFingerDoesNotFlipTwice() {
        var latch = INDSToggleLatch()
        let toggles: Set<INDSButton> = [.X]
        _ = latch.update(touching: [.X], toggles: toggles)
        // Same finger still down on later touchesMoved: no new edge, no flip.
        XCTAssertEqual(latch.update(touching: [.X], toggles: toggles), [.X])
        XCTAssertEqual(latch.update(touching: [.X], toggles: toggles), [.X])
    }

    func testResetReleasesEverything() {
        var latch = INDSToggleLatch()
        _ = latch.update(touching: [.A], toggles: [.A, .B])
        _ = latch.update(touching: [], toggles: [.A, .B])
        latch.reset()   // pause / hide / quit (releaseAllActiveInputs)
        XCTAssertTrue(latch.latched.isEmpty)
        XCTAssertEqual(latch.update(touching: [], toggles: [.A, .B]), [])
    }

    func testButtonLeavingToggleModeIsNotLeftLatched() {
        var latch = INDSToggleLatch()
        _ = latch.update(touching: [.A], toggles: [.A])
        _ = latch.update(touching: [], toggles: [.A])
        XCTAssertEqual(latch.update(touching: [], toggles: []), [])
    }

    func testToggleFlagPersistsAndOldLayoutsDecodeAsOff() throws {
        var entry = INDSButtonLayoutEntry(id: .a, normalizedX: 0.5, normalizedY: 0.5)
        XCTAssertFalse(entry.isToggle)
        entry.isToggle = true
        let back = try JSONDecoder().decode(INDSButtonLayoutEntry.self, from: JSONEncoder().encode(entry))
        XCTAssertTrue(back.isToggle)

        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entry)) as! [String: Any]
        json.removeValue(forKey: "isToggle")   // a layout saved before the option existed
        let old = try JSONDecoder().decode(INDSButtonLayoutEntry.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(old.isToggle)
    }

    func testOnlyFaceButtonsAndShouldersCanToggle() {
        for id in [INDSControllerButtonID.a, .b, .x, .y, .l, .r] { XCTAssertTrue(id.supportsToggle) }
        for id in [INDSControllerButtonID.dpad, .start, .select, .circlePad, .menu, .layout, .fastForward] {
            XCTAssertFalse(id.supportsToggle)
        }
    }

    // MARK: - Turbo engine on touch buttons

    private final class Recorder {
        var events: [(INDSButton, Bool)] = []
        lazy var engine: INDSTurboEngine = {
            let e = INDSTurboEngine { [unowned self] b, p in self.events.append((b, p)) }
            e.usesTimer = false
            return e
        }()
        var last: Bool? { events.last?.1 }
    }

    func testTurboButtonPulsesWhileHeldByTouch() {
        let r = Recorder()
        r.engine.isTurbo = { $0 == .A }
        r.engine.latchMode = { false }
        r.engine.apply(.A, pressed: true)            // the touch overlay's press
        XCTAssertEqual(r.last, true)
        r.engine.pulse(); XCTAssertEqual(r.last, false)
        r.engine.pulse(); XCTAssertEqual(r.last, true)
        r.engine.apply(.A, pressed: false)           // finger lifted
        XCTAssertEqual(r.last, false)
        let count = r.events.count
        r.engine.pulse()                             // nothing left to pulse
        XCTAssertEqual(r.events.count, count)
    }

    func testNonTurboButtonPassesThrough() {
        let r = Recorder()
        r.engine.isTurbo = { $0 == .A }
        r.engine.apply(.B, pressed: true)
        r.engine.pulse()
        XCTAssertEqual(r.events.count, 1)
        XCTAssertTrue(r.events[0].0 == .B && r.events[0].1)
    }

    func testLatchModeAndReleaseAllAndSuspend() {
        let r = Recorder()
        r.engine.isTurbo = { _ in true }
        r.engine.latchMode = { true }
        r.engine.apply(.X, pressed: true)
        r.engine.apply(.X, pressed: false)           // release ignored: keeps firing
        XCTAssertTrue(r.engine.held.contains(.X))
        r.engine.releaseAll()                        // pausing
        XCTAssertTrue(r.engine.held.isEmpty)
        XCTAssertEqual(r.last, false)

        r.engine.suspended = true                    // «Rapid fire off»
        r.events.removeAll()
        r.engine.apply(.X, pressed: true)
        XCTAssertEqual(r.events.count, 1)
        XCTAssertTrue(r.engine.held.isEmpty)
    }

    func testToggleLatchedButtonFiresAsTurbo() {
        // Both features together: a latched Toggle button reaches the engine as one press and
        // keeps firing until the second tap sends the release.
        let r = Recorder()
        r.engine.isTurbo = { $0 == .A }
        r.engine.latchMode = { false }
        var latch = INDSToggleLatch()
        var reported: Set<INDSButton> = []
        func touch(_ now: Set<INDSButton>) {
            let held = latch.update(touching: now, toggles: [.A])
            for b in held.subtracting(reported) { r.engine.apply(b, pressed: true) }
            for b in reported.subtracting(held) { r.engine.apply(b, pressed: false) }
            reported = held
        }
        touch([.A]); touch([])
        r.engine.pulse(); XCTAssertEqual(r.last, false)
        r.engine.pulse(); XCTAssertEqual(r.last, true)
        XCTAssertTrue(r.engine.held.contains(.A))
        touch([.A]); touch([])
        XCTAssertTrue(r.engine.held.isEmpty)
        XCTAssertEqual(r.last, false)
    }

    // MARK: - TURBO / HOLD modifier keys

    func testTapModifierThenButtonFlipsOnceAndSwallowsThePress() {
        var m = INDSPadModifier()
        m.press(.turbo, now: 0)
        m.release()                                           // finger lifts: still armed
        XCTAssertTrue(m.isArmed(.turbo, now: 1))
        XCTAssertEqual(m.buttonPressed(.A, now: 1), .turbo)   // tap A: flip turbo of A
        XCTAssertNil(m.armed)
        XCTAssertNil(m.buttonPressed(.A, now: 2))             // next tap on A is a normal press
    }

    func testHeldModifierStaysArmedForSeveralButtons() {
        var m = INDSPadModifier()
        m.press(.hold, now: 0)
        XCTAssertEqual(m.buttonPressed(.A, now: 1), .hold)
        XCTAssertEqual(m.buttonPressed(.B, now: 2), .hold)    // finger still on HOLD
        m.release()
        XCTAssertNil(m.armed)                                 // used while down: lifting puts it away
        XCTAssertNil(m.buttonPressed(.X, now: 3))
    }

    func testModifierTimesOutAndSecondTapDisarms() {
        var m = INDSPadModifier()
        m.press(.turbo, now: 0)
        m.release()
        XCTAssertNil(m.buttonPressed(.A, now: INDSPadModifier.armedTimeout + 1))   // stale: plain press
        m.press(.hold, now: 10)
        m.release()
        m.press(.hold, now: 11)                               // same key again: put away
        XCTAssertNil(m.buttonPressed(.A, now: 12))
    }

    func testModifierIgnoresNonEligibleButtonsAndSwitchesKind() {
        var m = INDSPadModifier()
        m.press(.turbo, now: 0)
        m.release()
        XCTAssertNil(m.buttonPressed(.start, now: 1))         // not an A/B/X/Y/L/R: stays armed, press goes through
        XCTAssertTrue(m.isArmed(.turbo, now: 1))
        m.press(.hold, now: 2)                                // switching key re-arms the other one
        m.release()
        XCTAssertEqual(m.buttonPressed(.L, now: 3), .hold)
    }

    func testHoldPreferenceFlipsGlobalSetAndIsHold() {
        let saved = INDSHoldPreferences.buttons
        defer { INDSHoldPreferences.buttons = saved }
        INDSHoldPreferences.buttons = []
        XCTAssertFalse(INDSHoldPreferences.buttons.contains(.A))
        INDSHoldPreferences.setHold(true, for: .A)
        XCTAssertTrue(INDSHoldPreferences.isHold(.A))
        INDSHoldPreferences.setHold(false, for: .A)
        XCTAssertFalse(INDSHoldPreferences.buttons.contains(.A))
    }
}
