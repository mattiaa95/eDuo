//
//  TurboSettingsSection.swift
//  eDuo
//
//  Turbo (rapid fire): which buttons, how fast, hold or latch. One section
//  shared by Settings › Controls and the controller mapping screen.
//
//  ⚠️ Turbo is NOT fast forward: turbo presses one button over and over, fast
//  forward speeds the whole game up. The footer says so.
//

import SwiftUI

struct INDSTurboSettingsSection: View {
    @State private var buttons = INDSTurboPreferences.buttons
    @State private var rate = INDSTurboPreferences.rateHz
    @State private var toggleMode = INDSTurboPreferences.toggleMode

    var body: some View {
        Section {
            ForEach(INDSTurboPreferences.eligible, id: \.rawValue) { button in
                Toggle(INDSTurboPreferences.displayName(button), isOn: Binding(
                    get: { buttons.contains(button) },
                    set: { isOn in
                        INDSTurboPreferences.setTurbo(isOn, for: button)
                        buttons = INDSTurboPreferences.buttons
                    }
                ))
            }

            Stepper {
                HStack {
                    Text("Speed")
                    Spacer()
                    Text(String(format: NSLocalizedString("%d presses/s", comment: "Rapid fire speed, presses per second"), rate))
                        .font(.body.monospacedDigit())
                        .foregroundColor(.secondary)
                }
            } onIncrement: {
                INDSTurboPreferences.rateHz = INDSTurboPattern.step(rate, by: 1)
                rate = INDSTurboPreferences.rateHz
            } onDecrement: {
                INDSTurboPreferences.rateHz = INDSTurboPattern.step(rate, by: -1)
                rate = INDSTurboPreferences.rateHz
            }

            Picker(NSLocalizedString("Mode", comment: "Rapid fire mode picker"), selection: $toggleMode) {
                Text(NSLocalizedString("While held", comment: "Rapid fire mode: fires while the button is held")).tag(false)
                Text(NSLocalizedString("Tap on / tap off", comment: "Rapid fire mode: one press starts firing, the next one stops")).tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: toggleMode) { _, newValue in
                INDSTurboPreferences.toggleMode = newValue
            }
        } header: {
            Text("Turbo")
        } footer: {
            Text(NSLocalizedString("A rapid-fire button presses itself over and over. This is not fast forward: the game keeps its normal speed.", comment: "Rapid fire explanation")
                 + " "
                 + NSLocalizedString("Works with the on-screen controls, a controller and a keyboard. A controller button set to «Rapid fire on/off» pauses it mid-game.", comment: "Turbo settings footer"))
        }
    }
}

/// «Hold (Toggle)» per button, plus the switch that puts the TURBO / HOLD keys on the pad. Hold here
/// is the same thing as the per-button Toggle in Customize Layout (see `INDSHoldPreferences`).
struct INDSHoldSettingsSection: View {
    @State private var held = Set(INDSTurboPreferences.eligible.filter(INDSHoldPreferences.isHold))
    @State private var showsKeys = INDSHoldPreferences.showsModifierKeys

    var body: some View {
        Section {
            ForEach(INDSTurboPreferences.eligible, id: \.rawValue) { button in
                Toggle(INDSTurboPreferences.displayName(button), isOn: Binding(
                    get: { held.contains(button) },
                    set: { isOn in
                        INDSHoldPreferences.setHold(isOn, for: button)
                        if isOn { held.insert(button) } else { held.remove(button) }
                    }
                ))
            }
        } header: {
            Text("Hold (Toggle)")
        } footer: {
            Text(NSLocalizedString("A held button stays pressed after one tap and lets go on the next tap. Same as Toggle in Customize Layout.", comment: "Hold settings footer"))
        }

        Section {
            Toggle(NSLocalizedString("Show Turbo/Hold buttons on pad", comment: "Settings switch: draws TURBO and HOLD keys on the on-screen controller"),
                   isOn: $showsKeys)
                .onChange(of: showsKeys) { _, newValue in
                    INDSHoldPreferences.showsModifierKeys = newValue
                }
        } footer: {
            Text(NSLocalizedString("Tap TURBO or HOLD, then A, B, X, Y, L or R, to switch that button on or off during a game. Move them in Customize Layout.", comment: "Modifier keys footer"))
        }
    }
}
