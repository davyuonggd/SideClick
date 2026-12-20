import Foundation
import Observation
import ServiceManagement
import SideClickCore

@MainActor
@Observable
final class AppState {
    var config: AppConfiguration {
        didSet {
            guard config != oldValue else { return }
            saveConfig()
            eventTapEngine.updateConfig(config)
        }
    }

    let configStore: ConfigStore
    let permissionManager: PermissionManager
    let activeAppMonitor: ActiveAppMonitor
    let eventTapEngine: EventTapEngine
    let hidInspector: HIDInspector

    private(set) var launchAtLoginEnabled: Bool = false
    private(set) var launchAtLoginError: String?

    var isRunningAsAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    var activeSourceLabel: String {
        ProfileResolver.activeSourceLabel(
            config: config,
            frontmostApp: activeAppMonitor.frontmostApp
        )
    }

    var statusText: String {
        if !permissionManager.isAccessibilityGranted {
            return "Permissions Needed"
        }
        if !config.isEnabled {
            return "Paused"
        }
        if !eventTapEngine.isTapActive {
            return "Tap Inactive"
        }
        return "Active"
    }

    init() {
        let store = ConfigStore()
        let initialConfig = store.load()

        self.configStore = store
        self.config = initialConfig
        self.permissionManager = PermissionManager()
        self.activeAppMonitor = ActiveAppMonitor()
        self.eventTapEngine = EventTapEngine(initialConfig: initialConfig)
        self.hidInspector = HIDInspector()

        eventTapEngine.updateFrontmostApp(activeAppMonitor.frontmostApp)

        activeAppMonitor.onFrontmostAppChange = { [weak self] app in
            self?.eventTapEngine.updateFrontmostApp(app)
        }

        permissionManager.onAccessibilityGranted = { [weak self] in
            self?.startEventTapIfPermitted()
        }

        refreshLaunchAtLoginStatus()
        startEventTapIfPermitted()

        if !permissionManager.isAccessibilityGranted {
            permissionManager.startPollingIfNeeded()
        }
    }

    func startEventTapIfPermitted() {
        guard permissionManager.isAccessibilityGranted else { return }
        if !eventTapEngine.isTapActive {
            eventTapEngine.start()
        }
    }

    func restartEventTap() {
        permissionManager.refresh()
        eventTapEngine.restart()
    }

    var activeMappedButtons: [MouseButton] {
        ProfileResolver.activeMappedButtons(
            config: config,
            frontmostApp: activeAppMonitor.frontmostApp
        )
    }

    func resolvedAction(for button: MouseButton) -> ResolvedButtonDecision {
        ProfileResolver.resolve(
            button: button,
            config: config,
            frontmostApp: activeAppMonitor.frontmostApp
        )
    }

    func addProfile(from app: FrontmostAppInfo) {
        let bundleID = app.bundleIdentifier ?? ""
        if !bundleID.isEmpty,
           config.appProfiles.contains(where: { $0.matchBundleID.caseInsensitiveCompare(bundleID) == .orderedSame }) {
            return
        }

        let newProfile = AppProfile(
            name: app.displayTitle,
            matchBundleID: bundleID,
            matchProcessKeywords: bundleID.isEmpty ? [app.processName.lowercased()] : [],
            isEnabled: true,
            button4Action: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], label: "["),
            button5Action: .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: [], label: "]")
        )
        config.appProfiles.append(newProfile)
    }

    func addCustomProfile(name: String, bundleID: String, keywords: [String]) {
        let newProfile = AppProfile(
            name: name.isEmpty ? "New Game Profile" : name,
            matchBundleID: bundleID,
            matchProcessKeywords: keywords,
            isEnabled: true,
            button4Action: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], label: "["),
            button5Action: .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: [], label: "]")
        )
        config.appProfiles.append(newProfile)
    }

    func deleteProfile(id: UUID) {
        config.appProfiles.removeAll { $0.id == id }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        guard isRunningAsAppBundle else {
            launchAtLoginError = "Launch at Login requires running the bundled SideClick.app."
            return
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginStatus()
        } catch {
            launchAtLoginError = error.localizedDescription
            refreshLaunchAtLoginStatus()
        }
    }

    func refreshLaunchAtLoginStatus() {
        guard isRunningAsAppBundle else {
            launchAtLoginEnabled = false
            return
        }
        launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
    }

    func shutdown() {
        eventTapEngine.cancelButtonCapture()
        hidInspector.stop()
        permissionManager.stopPolling()
        eventTapEngine.stop()
        activeAppMonitor.stop()
    }

    private func saveConfig() {
        try? configStore.save(config)
    }
}
