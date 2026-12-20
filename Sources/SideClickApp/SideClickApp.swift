import SwiftUI

@main
struct SideClickApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(appState: appState)
        } label: {
            Image(systemName: appState.config.isEnabled && appState.permissionManager.isAccessibilityGranted
                  ? "computermouse.fill"
                  : "computermouse")
        }
        .menuBarExtraStyle(.window)

        Window("SideClick Settings", id: "settings") {
            SettingsView(appState: appState)
        }
        .defaultSize(width: 720, height: 540)
    }
}
