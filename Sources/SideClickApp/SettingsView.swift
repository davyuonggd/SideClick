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
            appState.eventTapEngine.cancelButtonCapture()
            updateTesterState(for: newTab)
        }
        .onAppear {
            appState.permissionManager.refresh()
            appState.activeAppMonitor.refreshRunningApps()
            updateTesterState(for: selectedTab)
        }
        .onDisappear {
            appState.eventTapEngine.cancelButtonCapture()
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
    @State private var activeCaptureOwnerID: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Default Profile Card
                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Default (Desktop & Browsers)")
                                .font(.headline)
                            Text("Used when no per-app profile matches.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        ButtonMappingsEditor(
                            ownerID: "default",
                            mappingTitle: "Default",
                            buttonActions: $appState.config.defaultMapping.buttonActions,
                            eventTapEngine: appState.eventTapEngine,
                            detectedMaxButton: appState.hidInspector.maxDetectedButtonCount,
                            activeCaptureOwnerID: $activeCaptureOwnerID
                        )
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
                            AppProfileCard(
                                profile: $profile,
                                eventTapEngine: appState.eventTapEngine,
                                detectedMaxButton: appState.hidInspector.maxDetectedButtonCount,
                                activeCaptureOwnerID: $activeCaptureOwnerID
                            ) {
                                if activeCaptureOwnerID == profile.id.uuidString {
                                    activeCaptureOwnerID = nil
                                    appState.eventTapEngine.cancelButtonCapture()
                                }
                                appState.deleteProfile(id: profile.id)
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .onChange(of: appState.eventTapEngine.isCapturingButton) { _, capturing in
            if !capturing {
                activeCaptureOwnerID = nil
            }
        }
        .onDisappear {
            activeCaptureOwnerID = nil
            appState.eventTapEngine.cancelButtonCapture()
        }
        .sheet(isPresented: $showAddCustomSheet) {
            AddCustomProfileSheet { name, bundleID, keywords in
                appState.addCustomProfile(name: name, bundleID: bundleID, keywords: keywords)
            }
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

private struct ButtonMappingsEditor: View {
    let ownerID: String
    let mappingTitle: String
    @Binding var buttonActions: [Int64: ButtonAction]
    let eventTapEngine: EventTapEngine
    let detectedMaxButton: Int
    @Binding var activeCaptureOwnerID: String?

    @State private var escapeMonitor: Any?
    @State private var newlyAddedButtons: Set<Int64> = []
    @State private var recordingButtons: Set<Int64> = []

    private var sortedButtons: [MouseButton] {
        buttonActions.keys.sorted().compactMap { MouseButton(cgButtonNumber: $0) }
    }

    private var isThisEditorCapturing: Bool {
        activeCaptureOwnerID == ownerID && eventTapEngine.isCapturingButton
    }

    private var addableButtons: [MouseButton] {
        let maxDisplay = min(max(12, detectedMaxButton), 32)
        return (3...maxDisplay).compactMap { MouseButton(displayNumber: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if sortedButtons.isEmpty {
                Text("No extra mouse buttons mapped in this profile. Click below to add M3–M32.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                ForEach(sortedButtons) { button in
                    let isNewlyAdded = newlyAddedButtons.contains(button.cgButtonNumber)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(button.displayName)
                                .frame(width: 150, alignment: .leading)
                            KeyRecorderButton(
                                label: "\(mappingTitle) \(button.shortName)",
                                action: Binding(
                                    get: { buttonActions[button.cgButtonNumber] ?? .passThrough },
                                    set: { buttonActions[button.cgButtonNumber] = $0 }
                                ),
                                isNewlyAdded: isNewlyAdded,
                                onActionConfigured: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        _ = newlyAddedButtons.remove(button.cgButtonNumber)
                                        _ = recordingButtons.remove(button.cgButtonNumber)
                                    }
                                },
                                onRecordingChange: { isRecording in
                                    if isRecording {
                                        recordingButtons.insert(button.cgButtonNumber)
                                    } else {
                                        recordingButtons.remove(button.cgButtonNumber)
                                    }
                                }
                            )
                            DeleteMappingButton(button: button) {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    newlyAddedButtons.remove(button.cgButtonNumber)
                                    recordingButtons.remove(button.cgButtonNumber)
                                    buttonActions.removeValue(forKey: button.cgButtonNumber)
                                }
                            }
                        }

                        if isNewlyAdded {
                            let isRecording = recordingButtons.contains(button.cgButtonNumber)
                            Text(isRecording
                                 ? "Press any key or shortcut to bind, or press Esc to cancel."
                                 : "Choose a preset from the dropdown, or click Record to bind a hotkey.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 158)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, isNewlyAdded ? 6 : 1)
                    .background(
                        isNewlyAdded ? Color.primary.opacity(0.05) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(
                                isNewlyAdded ? Color.primary.opacity(0.15) : Color.clear,
                                lineWidth: 1
                            )
                    )
                }
            }

            HStack(spacing: 8) {
                if isThisEditorCapturing {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 8, height: 8)
                        Text("Press any extra mouse button (M3–M32)…")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    Button("Cancel") {
                        cancelCapture()
                    }
                    .controlSize(.small)
                } else {
                    Button {
                        startCapture()
                    } label: {
                        Label("Click Mouse Button…", systemImage: "cursorarrow.click")
                    }
                    .controlSize(.small)
                    .disabled(!eventTapEngine.isTapActive)
                    .help(eventTapEngine.isTapActive
                          ? "Click any extra button on your mouse (M3–M32) to add it"
                          : "Grant Accessibility permission to capture mouse buttons")
                }

                Menu {
                    ForEach(addableButtons) { button in
                        let alreadyAdded = buttonActions[button.cgButtonNumber] != nil
                        Button {
                            addButton(button)
                        } label: {
                            HStack {
                                Text(button.displayName)
                                if alreadyAdded {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        .disabled(alreadyAdded)
                    }
                } label: {
                    Label("Add Button", systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .controlSize(.small)
                .fixedSize()

                Spacer()

                Text("M1 & M2 protected")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.top, 2)
        }
        .onDisappear {
            if isThisEditorCapturing {
                cancelCapture()
            } else {
                removeEscapeMonitor()
            }
        }
    }

    private func addButton(_ button: MouseButton) {
        if buttonActions[button.cgButtonNumber] == nil {
            withAnimation(.easeInOut(duration: 0.2)) {
                buttonActions[button.cgButtonNumber] = .passThrough
                newlyAddedButtons.insert(button.cgButtonNumber)
            }
        }
    }

    private func startCapture() {
        removeEscapeMonitor()
        activeCaptureOwnerID = ownerID

        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            if event.keyCode == KeyCodeCatalog.escape {
                cancelCapture()
                return nil
            }
            return event
        }

        eventTapEngine.beginButtonCapture { capturedButton in
            removeEscapeMonitor()
            if activeCaptureOwnerID == ownerID {
                activeCaptureOwnerID = nil
            }
            addButton(capturedButton)
        }
    }

    private func cancelCapture() {
        removeEscapeMonitor()
        if activeCaptureOwnerID == ownerID {
            activeCaptureOwnerID = nil
        }
        eventTapEngine.cancelButtonCapture()
    }

    private func removeEscapeMonitor() {
        if let monitor = escapeMonitor {
            NSEvent.removeMonitor(monitor)
            escapeMonitor = nil
        }
    }
}

private struct DeleteMappingButton: View {
    let button: MouseButton
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(role: .destructive, action: action) {
            Image(systemName: isHovered ? "minus.circle.fill" : "minus.circle")
                .foregroundStyle(isHovered ? Color.red : Color.red.opacity(0.8))
                .padding(3)
                .background(
                    isHovered ? Color.red.opacity(0.14) : Color.clear,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
        .help("Remove mapping (returns \(button.shortName) to Pass Through)")
        .accessibilityLabel("Remove \(button.shortName) mapping")
    }
}

private struct AppProfileCard: View {
    @Binding var profile: AppProfile
    let eventTapEngine: EventTapEngine
    let detectedMaxButton: Int
    @Binding var activeCaptureOwnerID: String?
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

                ButtonMappingsEditor(
                    ownerID: profile.id.uuidString,
                    mappingTitle: profile.name,
                    buttonActions: $profile.buttonActions,
                    eventTapEngine: eventTapEngine,
                    detectedMaxButton: detectedMaxButton,
                    activeCaptureOwnerID: $activeCaptureOwnerID
                )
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

    private var displayedButtonNumbers: [Int] {
        let maxFromHID = appState.hidInspector.scopedDetectedButtonCount
        let maxFromTap = appState.eventTapEngine.pressedButtons.map(\.displayNumber).max() ?? 0
        let maxFromMapped = appState.activeMappedButtons.map(\.displayNumber).max() ?? 0
        let upperBound = min(max(maxFromHID, maxFromTap, maxFromMapped, 5), 32)
        return Array(1...upperBound)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Interactive connected device filter pills
            if !appState.hidInspector.connectedMice.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            if appState.hidInspector.connectedMice.count > 1 {
                                DeviceFilterPill(
                                    title: "All",
                                    systemImage: "computermouse.fill",
                                    isSelected: appState.hidInspector.selectedDeviceID == nil
                                ) {
                                    appState.hidInspector.selectDevice(id: nil)
                                }
                            }

                            ForEach(appState.hidInspector.connectedMice) { device in
                                let isSingleDevice = appState.hidInspector.connectedMice.count == 1
                                let isSelected = isSingleDevice || appState.hidInspector.selectedDeviceID == device.id
                                let label = device.buttonCount > 0
                                    ? "\(device.name) (\(device.buttonCount) buttons)"
                                    : device.name
                                DeviceFilterPill(
                                    title: label,
                                    systemImage: "computermouse",
                                    isSelected: isSelected
                                ) {
                                    if isSingleDevice {
                                        appState.hidInspector.selectDevice(id: device.id)
                                    } else {
                                        appState.hidInspector.selectDevice(id: isSelected ? nil : device.id)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 1)
                    }

                    if appState.hidInspector.connectedMice.count > 1 {
                        Text("Click a mouse to filter Live Tester.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Live button press indicators for M1–MN
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 145), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(displayedButtonNumbers, id: \.self) { displayNumber in
                        if displayNumber <= 2 {
                            let isPressed = appState.hidInspector.scopedPressedHIDButtons.contains(UInt32(displayNumber))
                            buttonIndicator(
                                title: displayNumber == 1 ? "Left Click (M1)" : "Right Click (M2)",
                                subtitle: "Protected (OS)",
                                isPressed: isPressed,
                                activeColor: .blue
                            )
                        } else if let button = MouseButton(displayNumber: displayNumber) {
                            let isPressed = appState.eventTapEngine.pressedButtons.contains(button)
                                || appState.hidInspector.scopedPressedHIDButtons.contains(UInt32(displayNumber))
                            buttonIndicator(
                                title: button.displayName,
                                subtitle: appState.resolvedAction(for: button).action.displayName,
                                isPressed: isPressed,
                                activeColor: .green
                            )
                        }
                    }
                }
            }
            .frame(maxHeight: 150)

            // Key reception test field
            GroupBox("Key Reception Test Field") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Click inside this box and press any mouse button mapped to a key (M3–M32) to confirm synthesized key presses arrive.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        TextField("Press any mapped mouse button here…", text: $testFieldText)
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
                                    .font(.caption.bold().monospaced())
                                Text(entry.isDown ? "↓" : "↑")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(entry.isDown ? .green : .secondary)
                                Text(entry.actionDescription)
                                    .font(.caption.monospaced())
                                    .lineLimit(1)
                                Spacer()
                                Text(entry.sourceLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .listStyle(.plain)
                        .frame(minHeight: 140)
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
                        } else if let selected = appState.hidInspector.selectedDevice {
                            let detail = selected.buttonCount > 0
                                ? "\(selected.name) (\(selected.buttonCount) buttons)"
                                : selected.name
                            Text("Showing: \(detail)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        } else {
                            let summary = appState.hidInspector.connectedMice
                                .map { $0.buttonCount > 0 ? "\($0.name) (\($0.buttonCount))" : $0.name }
                                .joined(separator: ", ")
                            Text("Devices: \(summary)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        List(appState.hidInspector.scopedRecentEvents) { entry in
                            HStack(spacing: 6) {
                                Text(entry.buttonLabel)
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
                        .frame(minHeight: 140)
                    }
                    .padding(4)
                }
            }
        }
        .padding(20)
    }

    private func buttonIndicator(
        title: String,
        subtitle: String,
        isPressed: Bool,
        activeColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isPressed ? activeColor : Color.secondary.opacity(0.35))
                    .frame(width: 9, height: 9)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
            }
            Text(subtitle)
                .font(.caption2.monospaced())
                .foregroundStyle(isPressed ? .primary : .secondary)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isPressed ? activeColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isPressed ? activeColor : Color(nsColor: .separatorColor), lineWidth: 1)
        )
    }
}

private struct DeviceFilterPill: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(backgroundColor, in: Capsule())
            .overlay(
                Capsule()
                    .stroke(borderColor, lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }

    private var backgroundColor: Color {
        if isSelected {
            return .accentColor
        }
        if isHovered {
            return Color.primary.opacity(0.10)
        }
        return Color(nsColor: .controlBackgroundColor)
    }

    private var borderColor: Color {
        if isSelected {
            return .accentColor
        }
        return Color(nsColor: .separatorColor).opacity(isHovered ? 0.9 : 0.6)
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
                            description: "Required for CGEventTap to intercept extra mouse buttons (M3–M32) and send synthesized keys or swipe gestures.",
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
                            description: "Optional — enables raw IOHIDManager mouse diagnostics in Live Tester and reliable recording of macOS system hotkeys (such as Mission Control).",
                            isGranted: appState.permissionManager.isInputMonitoringGranted,
                            primaryButtonTitle: "Request / Open Settings",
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

                        Text("SideClick listens strictly to otherMouseDown / otherMouseUp (extra buttons M3–M32). Left & Right click and all mouse movement packets bypass SideClick completely for zero cursor latency at high polling rates.")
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

                GroupBox("About & Support") {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("SideClick")
                                    .font(.headline)
                                Text("(by DavyUongGD)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("·")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                Text(AppLinks.appVersionString)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text("SideClick is free to use. If it helps your workflow, voluntary tips are appreciated.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            NSWorkspace.shared.open(AppLinks.buyMeACoffee)
                        } label: {
                            Label("Buy Me a Coffee", systemImage: "cup.and.saucer.fill")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Open Buy Me a Coffee in your browser")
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
