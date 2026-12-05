import SwiftUI

@main
struct eNDSApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var romLibrary = ROMListViewModel()

    var body: some Scene {
        WindowGroup {
            if INDSLaunchFlags.openControlsSettings {
                // `-eNDSOpenControlsSettings hold` shows only the Hold section (it is below the fold).
                if INDSLaunchFlags.argument(after: "-eNDSOpenControlsSettings") == "hold" {
                    NavigationStack { Form { INDSHoldSettingsSection() }.navigationTitle("Controls") }
                } else {
                    NavigationStack { ControlsSettingsView() }
                }
            } else if INDSLaunchFlags.openLayoutEditor {
                NavigationStack { INDSLayoutEditorView() }
            } else if INDSLaunchFlags.openMapping {
                NavigationStack { ButtonMappingView() }
            } else {
                ContentView()
                    .environmentObject(romLibrary)
                    .onOpenURL { url in
                        AppDelegate.handleFileURL(url)
                    }
            }
        }
    }
}
