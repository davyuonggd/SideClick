import AppKit
import SideClickCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var selectedTab: SettingsTab = .profiles

    enum SettingsTab: Hashable {
        case profiles
        case tester
        case permissions
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ProfilesTabView(appState: appState)
                .tabItem {
                    Label("Profiles", systemImage: "square.stack.3d.up")
                }
                .tag(SettingsTab.profiles)

            LiveTesterTabView(appState: appState)
                .tabItem {
                    Label("Live Tester", systemImage: "computermouse")
                }
                .tag(SettingsTab.tester)

            PermissionsTabView(appState: appState)
                .tabItem {
                    Label("Permissions & General", systemImage: "lock.shield")
                }
                .tag(SettingsTab.permissions)
        }
        .frame(minWidth: 680, minHeight: 500)
        .onChange(of: selectedTab) { _, newTab in
            updateTesterState(for: newTab)
        }
        .onAppear {
            appState.permissionManager.refresh()
            appState.activeAppMonitor.refreshRunningApps()
            updateTesterState(for: selectedTab)
        }
        .onDisappear {
            appState.eventTapEngine.setTesterActive(false)
            appState.hidInspector.stop()
        }
    }

    private func updateTesterState(for tab: SettingsTab) {
        let active = (tab == .tester)
        appState.eventTapEngine.setTesterActive(active)
        if active {
            appState.hidInspector.start()
        } else {
            appState.hidInspector.stop()
        }
    }
}

private struct ProfilesTabView: View {
    @Bindable var appState: AppState
    @State private var showAddCustomSheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Global Override Card
                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Global Override (Force Active Everywhere)")
                                    .font(.headline)
                                Text("Applies these keys in every app regardless of frontmost window.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $appState.config.forceGlobalOverride)
                                .labelsHidden()
                        }

                        mappingRow(title: "Mouse 4 (Back)", action: $appState.config.globalOverrideMapping.button4Action)
                        mappingRow(title: "Mouse 5 (Forward)", action: $appState.config.globalOverrideMapping.button5Action)
                    }
                    .padding(6)
                }

                // Default Profile Card
                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Default (Desktop & Browsers)")
                                .font(.headline)
                            Text("Used when no per-app profile matches and Global Override is off.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        mappingRow(title: "Mouse 4 (Back)", action: $appState.config.defaultMapping.button4Action)
                        mappingRow(title: "Mouse 5 (Forward)", action: $appState.config.defaultMapping.button5Action)
                    }
                    .padding(6)
                }

                // Per-App Profiles
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Per-App Profiles")
                            .font(.headline)
                        Spacer()

                        Menu("Add Running App…") {
                            let apps = appState.activeAppMonitor.runningApps
                            if apps.isEmpty {
                                Text("No running apps found")
                            } else {
                                ForEach(apps) { app in
                                    Button(app.displayTitle) {
                                        appState.addProfile(from: app)
                                    }
                                }
                            }
                        }

                        Button("Choose .app…") {
                            chooseApplicationBundle()
                        }

                        Button("New Custom Profile") {
                            showAddCustomSheet = true
                        }
                    }

                    if appState.config.appProfiles.isEmpty {
                        Text("No app profiles configured yet. Add Path of Exile 2 or another game above.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ForEach($appState.config.appProfiles) { $profile in
                            AppProfileCard(profile: $profile) {
                                appState.deleteProfile(id: profile.id)
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $showAddCustomSheet) {
            AddCustomProfileSheet { name, bundleID, keywords in
                appState.addCustomProfile(name: name, bundleID: bundleID, keywords: keywords)
            }
        }
    }

    private func mappingRow(title: String, action: Binding<ButtonAction>) -> some View {
        HStack {
            Text(title)
                .frame(width: 140, alignment: .leading)
            Spacer()
            KeyRecorderButton(label: title, action: action)
        }
    }

    private func chooseApplicationBundle() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "Add Profile"

        if panel.runModal() == .OK, let url = panel.url {
            let bundle = Bundle(url: url)
            let name = url.deletingPathExtension().lastPathComponent
            let bundleID = bundle?.bundleIdentifier ?? ""
            let info = FrontmostAppInfo(
                bundleIdentifier: bundleID.isEmpty ? nil : bundleID,
                processName: name,
                localizedName: name
            )
            appState.addProfile(from: info)
        }
    }
}

private struct AppProfileCard: View {
    @Binding var profile: AppProfile
    let onDelete: () -> Void

    @State private var keywordsText: String = ""

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Toggle("", isOn: $profile.isEnabled)
                        .labelsHidden()

                    TextField("Profile Name", text: $profile.name)
                        .textFieldStyle(.plain)
                        .font(.headline)

                    Spacer()

                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .help("Delete profile")
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bundle ID (optional exact match)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TextField("e.g. com.grindinggear.PathOfExile2", text: $profile.matchBundleID)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Match Keywords (comma-separated)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TextField("e.g. path of exile, pathofexile, poe2", text: $keywordsText)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption)
                            .onAppear {
                                keywordsText = profile.matchProcessKeywords.joined(separator: ", ")
                            }
                            .onChange(of: keywordsText) { _, newValue in
                                profile.matchProcessKeywords = newValue
                                    .split(separator: ",")
                                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                    .filter { !$0.isEmpty }
                            }
                    }
                }

                Divider()

                HStack {
                    Text("Mouse 4 (Back)")
                        .frame(width: 140, alignment: .leading)
                    Spacer()
                    KeyRecorderButton(label: "\(profile.name) Mouse 4", action: $profile.button4Action)
                }

                HStack {
                    Text("Mouse 5 (Forward)")
                        .frame(width: 140, alignment: .leading)
                    Spacer()
                    KeyRecorderButton(label: "\(profile.name) Mouse 5", action: $profile.button5Action)
                }
            }
            .padding(6)
        }
    }
}

private struct AddCustomProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var bundleID = ""
    @State private var keywordsText = ""

    let onCreate: (String, String, [String]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Game / App Profile")
                .font(.headline)

            Form {
                TextField("Profile Name", text: $name)
                TextField("Bundle ID (optional)", text: $bundleID)
                TextField("Keywords (comma-separated)", text: $keywordsText)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                Button("Add Profile") {
                    let keywords = keywordsText
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    onCreate(name, bundleID.trimmingCharacters(in: .whitespacesAndNewlines), keywords)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

private struct LiveTesterTabView: View {
    @Bindable var appState: AppState
    @State private var testFieldText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Live button press indicators
            HStack(spacing: 16) {
                buttonIndicator(
                    title: "Mouse 4 (Back)",
                    subtitle: appState.resolvedAction(for: .button4).action.displayName,
                    isPressed: appState.eventTapEngine.button4Pressed
                )
                buttonIndicator(
                    title: "Mouse 5 (Forward)",
                    subtitle: appState.resolvedAction(for: .button5).action.displayName,
                    isPressed: appState.eventTapEngine.button5Pressed
                )
            }

            // Key reception test field
            GroupBox("Key Reception Test Field") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Click inside this box, enable Global Override in the menu bar (or Profiles tab), and press Mouse 4 / Mouse 5 to confirm synthesized keys arrive.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("Press Mouse 4 or Mouse 5 here…", text: $testFieldText)
                            .textFieldStyle(.roundedBorder)
                            .font(.body.monospaced())
                        Button("Clear") {
                            testFieldText = ""
                        }
                    }
                }
                .padding(6)
            }

            // Split logs: CGEventTap vs raw IOHIDManager
            HStack(alignment: .top, spacing: 12) {
                GroupBox {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("CGEventTap Decisions")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Button("Clear") {
                                appState.eventTapEngine.clearTelemetry()
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }

                        if !appState.eventTapEngine.isTapActive {
                            Text("Event tap is not active. Grant Accessibility permission in the Permissions tab.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        List(appState.eventTapEngine.recentEvents) { entry in
                            HStack(spacing: 6) {
                                Text(entry.button.shortName)
                                    .font(.caption.bold())
                                Text(entry.isDown ? "↓" : "↑")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(entry.isDown ? .green : .secondary)
                                Text(entry.actionDescription)
                                    .font(.caption.monospaced())
                                Spacer()
                                Text(entry.sourceLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .listStyle(.plain)
                        .frame(minHeight: 160)
                    }
                    .padding(4)
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Raw HID Mouse Readout")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Button("Clear") {
                                appState.hidInspector.clearLogs()
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }

                        if let error = appState.hidInspector.lastError {
                            Text(error)
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        } else if appState.hidInspector.connectedMice.isEmpty {
                            Text("No HID mice detected yet.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Devices: \(appState.hidInspector.connectedMice.joined(separator: ", "))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        List(appState.hidInspector.recentEvents) { entry in
                            HStack(spacing: 6) {
                                Text("Btn \(entry.usage)")
                                    .font(.caption.bold().monospaced())
                                Text(entry.isPressed ? "↓" : "↑")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(entry.isPressed ? .blue : .secondary)
                                Spacer()
                                Text(entry.deviceName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .listStyle(.plain)
                        .frame(minHeight: 160)
                    }
                    .padding(4)
                }
            }
        }
        .padding(20)
    }

    private func buttonIndicator(title: String, subtitle: String, isPressed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Circle()
                    .fill(isPressed ? Color.green : Color.secondary.opacity(0.35))
                    .frame(width: 10, height: 10)
                Text(title)
                    .font(.headline)
                Spacer()
                Text(isPressed ? "PRESSED" : "Idle")
                    .font(.caption2.bold())
                    .foregroundStyle(isPressed ? .green : .secondary)
            }
            Text("Maps to: \(subtitle)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isPressed ? Color.green.opacity(0.14) : Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isPressed ? Color.green : Color(nsColor: .separatorColor), lineWidth: 1)
        )
    }
}

private struct PermissionsTabView: View {
    @Bindable var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GroupBox("macOS Permissions") {
                    VStack(alignment: .leading, spacing: 14) {
                        permissionRow(
                            title: "Accessibility",
                            description: "Required for CGEventTap to intercept Mouse 4 & 5 and send synthesized keystrokes to Path of Exile 2.",
                            isGranted: appState.permissionManager.isAccessibilityGranted,
                            primaryButtonTitle: "Request / Open Settings",
                            action: {
                                appState.permissionManager.requestAccessibility()
                                appState.permissionManager.openAccessibilitySettings()
                            }
                        )

                        Divider()

                        permissionRow(
                            title: "Input Monitoring",
                            description: "Optional — enables raw IOHIDManager mouse button diagnostics in the Live Tester tab.",
                            isGranted: appState.permissionManager.isInputMonitoringGranted,
                            primaryButtonTitle: "Open Settings",
                            action: {
                                appState.permissionManager.requestInputMonitoring()
                                appState.permissionManager.openInputMonitoringSettings()
                            }
                        )
                    }
                    .padding(8)
                }

                GroupBox("Event Tap Engine") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Circle()
                                .fill(appState.eventTapEngine.isTapActive ? Color.green : Color.orange)
                                .frame(width: 10, height: 10)
                            Text(appState.eventTapEngine.isTapActive
                                 ? "Active (\(appState.eventTapEngine.tapLocationLabel) Tap)"
                                 : "Inactive")
                                .font(.headline)
                            Spacer()
                            Button("Restart Event Tap") {
                                appState.restartEventTap()
                            }
                        }

                        if let error = appState.eventTapEngine.lastError {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        Text("SideClick listens strictly to otherMouseDown / otherMouseUp (buttons 4 & 5). Mouse movement packets bypass SideClick completely for zero cursor latency at high polling rates.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(8)
                }

                GroupBox("General") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(
                            "Launch SideClick at Login",
                            isOn: Binding(
                                get: { appState.launchAtLoginEnabled },
                                set: { appState.setLaunchAtLogin($0) }
                            )
                        )
                        .disabled(!appState.isRunningAsAppBundle)

                        if !appState.isRunningAsAppBundle {
                            Text("Run the bundled SideClick.app (built via ./scripts/bundle_app.sh) to enable Launch at Login.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let error = appState.launchAtLoginError {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }

                        Divider()

                        HStack {
                            Text("Config File")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(appState.configStore.fileURL.path)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Button("Reveal") {
                                NSWorkspace.shared.activateFileViewerSelecting([appState.configStore.fileURL])
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                    .padding(8)
                }
            }
            .padding(20)
        }
        .onAppear {
            appState.permissionManager.refresh()
            appState.refreshLaunchAtLoginStatus()
        }
    }

    private func permissionRow(
        title: String,
        description: String,
        isGranted: Bool,
        primaryButtonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isGranted ? .green : .orange)
                .font(.title3)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.headline)
                    Text(isGranted ? "Granted" : "Not Granted")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isGranted ? .green : .orange)
                }
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(primaryButtonTitle, action: action)
                .buttonStyle(.bordered)
        }
    }
}
