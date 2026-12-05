//
//  INDSTurboPreferences.swift
//  eDuo
//
//  Which buttons auto-fire while held. This is a preference, not a property
//  of the controller layout: it applies equally to the touch overlay, to a
//  game controller and to a keyboard, and the layout only knows about the
//  first of the three. Rate and hold/latch mode are configurable (iGBA has
//  the same ladder); a controller's «Rapid fire on/off» pauses all of it.
//

import Foundation

enum INDSTurboPreferences {
    /// Action buttons only. Turbo on the d-pad or on Start does nothing
    /// useful and does open the door to menus flickering on their own.
    static let eligible: [INDSButton] = [.A, .B, .X, .Y, .L, .R]

    private static let key = "eNDSTurboButtons"

    static var buttons: Set<INDSButton> {
        get {
            let raw = UserDefaults.standard.array(forKey: key) as? [Int] ?? []
            return Set(raw.compactMap(INDSButton.init(rawValue:)))
        }
        set {
            UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: key)
        }
    }

    static func isTurbo(_ button: INDSButton) -> Bool { buttons.contains(button) }

    static func setTurbo(_ on: Bool, for button: INDSButton) {
        var set = buttons
        if on { set.insert(button) } else { set.remove(button) }
        buttons = set
    }

    static var isAnyEnabled: Bool { !buttons.isEmpty }

    private static let rateKey = "eNDSTurboRateHz"
    private static let toggleModeKey = "eNDSTurboToggleMode"

    /// Presses per second (`INDSTurboPattern.rates`).
    static var rateHz: Int {
        get { INDSTurboPattern.clampedRate(UserDefaults.standard.integer(forKey: rateKey)) }
        set { UserDefaults.standard.set(INDSTurboPattern.clampedRate(newValue), forKey: rateKey) }
    }

    /// false = fires while held; true = one tap latches it and
    /// another releases it.
    static var toggleMode: Bool {
        get { UserDefaults.standard.bool(forKey: toggleModeKey) }
        set { UserDefaults.standard.set(newValue, forKey: toggleModeKey) }
    }

    static func displayName(_ button: INDSButton) -> String {
        switch button {
        case .A: return "A"
        case .B: return "B"
        case .X: return "X"
        case .Y: return "Y"
        case .L: return "L"
        case .R: return "R"
        default: return ""
        }
    }
}

/// The rapid-fire machine, shared by the DS and the 3DS game screens (before,
/// it lived inside `NDSRomViewController`, so 3DS games had no turbo at all).
/// Every input source (touch overlay, controller, keyboard) calls `apply`
/// after merging; whatever should reach the core comes out of `output`.
/// Preferences are read through closures so tests can drive it without
/// touching UserDefaults or a real clock.
final class INDSTurboEngine {
    /// Where the (possibly pulsed) press goes: the core's setButton.
    private let output: (INDSButton, Bool) -> Void
    var isTurbo: (INDSButton) -> Bool = INDSTurboPreferences.isTurbo
    var latchMode: () -> Bool = { INDSTurboPreferences.toggleMode }
    var rateHz: () -> Int = { INDSTurboPreferences.rateHz }
    /// A controller's «Rapid fire on/off»: for this session only.
    var suspended = false
    /// When false no Timer is scheduled; tests call `pulse()` themselves.
    var usesTimer = true

    private(set) var held: Set<INDSButton> = []
    private(set) var phaseOn = true
    private var timer: Timer?

    init(output: @escaping (INDSButton, Bool) -> Void) { self.output = output }

    func apply(_ button: INDSButton, pressed: Bool) {
        guard !suspended, isTurbo(button) else {
            output(button, pressed)
            return
        }
        // Latch mode: a press starts firing, the next press stops it, and
        // releases do nothing.
        if latchMode() {
            guard pressed else { return }
            if held.contains(button) {
                held.remove(button)
                output(button, false)
                if held.isEmpty { stopTimer() }
                return
            }
        }
        if pressed {
            held.insert(button)
            // The first press goes in immediately: waiting for the first
            // pulse feels like the button did not respond. The WHOLE chord is
            // re-pressed: if the phase was OFF, the ones already on turbo
            // would sit released until the next tick.
            phaseOn = true
            for b in held { output(b, true) }
            startTimer()
        } else {
            held.remove(button)
            output(button, false)
            if held.isEmpty { stopTimer() }
        }
    }

    /// One phase flip (the timer's tick).
    func pulse() {
        phaseOn.toggle()
        for b in held { output(b, phaseOn) }
    }

    /// Releases everything that was on turbo. Without this, pausing with a
    /// button held leaves the key down inside the emulator forever.
    func releaseAll() {
        stopTimer()
        for b in held { output(b, false) }
        held.removeAll()
    }

    // A Timer, not the display link: frame accuracy is not needed here.
    private func startTimer() {
        guard usesTimer, timer == nil else { return }
        let phase = 1.0 / Double(2 * INDSTurboPattern.clampedRate(rateHz()))
        // The first pulse is held `firstPulseHold` before the blinking starts
        // (`INDSTurboPattern.isOn`): firing at once, a normal tap went
        // ON-OFF-ON and the game counted two presses.
        let t = Timer(fire: Date().addingTimeInterval(INDSTurboPattern.firstPulseHold),
                      interval: phase, repeats: true) { [weak self] _ in self?.pulse() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    deinit { timer?.invalidate() }
}

// MARK: - Hold (tap to hold) preference

/// «Hold (Toggle)»: which buttons latch down with one tap and let go with the next. It is the
/// global twin of the per-button `isToggle` in the layout editor, and the two are OR'd: a button
/// holds if either says so. Turning it off here also clears the layout's flag, or the switch
/// would look off while the button still latched.
enum INDSHoldPreferences {
    private static let key = "eNDSHoldButtons"

    static var buttons: Set<INDSButton> {
        get {
            let raw = UserDefaults.standard.array(forKey: key) as? [Int] ?? []
            return Set(raw.compactMap(INDSButton.init(rawValue:)))
        }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: key) }
    }

    /// Hold as the player sees it: the global switch or the layout's own flag.
    static func isHold(_ button: INDSButton) -> Bool {
        buttons.contains(button) || layoutHolds(button)
    }

    private static func layoutHolds(_ button: INDSButton) -> Bool {
        guard let custom = INDSControllerLayoutManager.shared.persistedLayout else { return false }
        return [custom.portrait, custom.landscape].contains { layout in
            layout.buttons.contains { $0.isToggle && $0.id.supportsToggle && $0.id.indsButton == button }
        }
    }

    static func setHold(_ on: Bool, for button: INDSButton) {
        var set = buttons
        if on { set.insert(button) } else { set.remove(button) }
        buttons = set
        guard !on, layoutHolds(button), var custom = INDSControllerLayoutManager.shared.persistedLayout else { return }
        for id in INDSControllerButtonID.allCases where id.indsButton == button {
            custom.portrait.updateEntry(for: id) { $0.isToggle = false }
            custom.landscape.updateEntry(for: id) { $0.isToggle = false }
        }
        INDSControllerLayoutManager.shared.activeLayout = custom
    }

    private static let showKey = "eNDSShowModifierKeys"

    /// «Show Turbo/Hold buttons on pad». Off by default so no current layout gets covered.
    static var showsModifierKeys: Bool {
        get { UserDefaults.standard.bool(forKey: showKey) }
        set { UserDefaults.standard.set(newValue, forKey: showKey) }
    }
}

// MARK: - On-screen TURBO / HOLD modifier keys

enum INDSModifierKind { case turbo, hold }

/// The bookkeeping behind the TURBO and HOLD keys, free of UIKit so it can be tested. Press a key,
/// then a button: the button's turbo (or hold) flips and the button press itself is not sent.
/// Works both ways, like a real modifier:
/// - tap the key, let go, then tap the button (the key stays armed until used, pressed again, or
///   `armedTimeout` seconds pass), or
/// - keep a finger on the key and tap several buttons (it stays armed until that finger lifts).
struct INDSPadModifier {
    static let armedTimeout: TimeInterval = 4

    private(set) var armed: INDSModifierKind?
    private var armedAt: TimeInterval = 0
    private var fingerDown = false
    private var usedWhileDown = false

    func isArmed(_ kind: INDSModifierKind, now: TimeInterval) -> Bool {
        armed == kind && now - armedAt <= Self.armedTimeout
    }

    /// A finger lands on a modifier key.
    mutating func press(_ kind: INDSModifierKind, now: TimeInterval) {
        if isArmed(kind, now: now) {          // second tap puts it away
            armed = nil
            fingerDown = false
            return
        }
        armed = kind
        armedAt = now
        fingerDown = true
        usedWhileDown = false
    }

    /// The finger on the modifier key lifts.
    mutating func release() {
        if fingerDown, usedWhileDown { armed = nil }
        fingerDown = false
    }

    /// A finger lands on `button`. Returns what to flip when a modifier is armed (and the press
    /// must be swallowed), nil when the button is just a button.
    mutating func buttonPressed(_ button: INDSButton, now: TimeInterval) -> INDSModifierKind? {
        guard let kind = armed, now - armedAt <= Self.armedTimeout else { armed = nil; return nil }
        guard INDSTurboPreferences.eligible.contains(button) else { return nil }
        if fingerDown {
            usedWhileDown = true
            armedAt = now
        } else {
            armed = nil
        }
        return kind
    }

    mutating func reset() {
        armed = nil
        fingerDown = false
        usedWhileDown = false
    }
}
