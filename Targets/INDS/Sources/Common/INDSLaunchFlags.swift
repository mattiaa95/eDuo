import SwiftUI
import Foundation

/// Process-level launch flags. `screenshotHarness` drives the App Store
/// screenshot UITest runs: it keeps the app in its true "fresh device, no
/// controller" presentation, which the simulator can't reproduce naturally
/// (the host keyboard registers as a connected gamepad and would hide the
/// touch overlay in every capture).
enum INDSLaunchFlags {
    // Capture/layout flags exist only in Debug builds: Release binaries carry no
    // screenshot mode (App Review 5.6 hygiene).
    #if DEBUG
    static let screenshotHarness =
        ProcessInfo.processInfo.arguments.contains("-eNDSScreenshotHarness")
    #else
    static let screenshotHarness = false
    #endif

    /// `-eNDSOpenMapping`: starts straight on the controller mapping screen,
    /// for simulator captures (no way to tap through Settings headless).
    #if DEBUG
    static let openMapping =
        ProcessInfo.processInfo.arguments.contains("-eNDSOpenMapping")
    #else
    static let openMapping = false
    #endif

    /// `-eNDSAutoOpen <text>`: opens the first library game whose name contains
    /// `text` as soon as the library shows. Only for the layout checks
    /// (`scripts/duo_layout_check.sh`), which cannot tap the inner display.
    #if DEBUG
    static let autoOpen: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-eNDSAutoOpen"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()
    #else
    static let autoOpen: String? = nil
    #endif
}

/// Opens the game named by `-eNDSAutoOpen` once the library has it. Inert
/// (no state change, no destination) when the flag is absent.
struct INDSAutoOpenModifier: ViewModifier {
    let roms: [ROMFile]
    @State private var rom: ROMFile?
    @State private var isOpen = false

    func body(content: Content) -> some View {
        content
            .navigationDestination(isPresented: $isOpen) {
                if let rom { EmulationView(rom: rom) }
            }
            .onAppear(perform: open)
            .onChange(of: roms) { open() }
            #if DEBUG
            // `-eDuoAutoplayExitLoop N` reopens the same game after each exit (INDSDebugAutoplay).
            .onReceive(NotificationCenter.default.publisher(for: .init("eDuoAutoOpenAgain"))) { _ in
                guard let key = INDSLaunchFlags.autoOpen else { return }
                rom = roms.first { $0.filename.localizedCaseInsensitiveContains(key) }
                isOpen = rom != nil
            }
            #endif
    }

    private func open() {
        guard let key = INDSLaunchFlags.autoOpen, rom == nil else { return }
        rom = roms.first { $0.filename.localizedCaseInsensitiveContains(key) }
        isOpen = rom != nil
    }
}
