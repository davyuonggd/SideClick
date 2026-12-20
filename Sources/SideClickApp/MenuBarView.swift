import AppKit
import SideClickCore
import SwiftUI

struct MenuBarView: View {
    @Bindable var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 8) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 9, height: 9)
                Text("SideClick")
                    .font(.headline)
                Spacer()
                Text(appState.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !appState.permissionManager.isAccessibilityGranted {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Accessibility permission is required to intercept extra mouse buttons (M3–M32) and send actions to your apps & games.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Grant Accessibility Permission…") {
                        appState.permissionManager.requestAccessibility()
                        appState.permissionManager.openAccessibilitySettings()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(8)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            Divider()

            // Quick toggles
            Toggle("Enable SideClick", isOn: $appState.config.isEnabled)
            Toggle("Force Game Mapping Everywhere", isOn: $appState.config.forceGlobalOverride)
                .disabled(!appState.config.isEnabled)

            Divider()

            // Current active context
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Active App")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(appState.activeAppMonitor.frontmostApp?.displayTitle ?? "None")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                }

                HStack {
                    Text("Active Profile")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(appState.activeSourceLabel)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(profileBadgeColor.opacity(0.18), in: Capsule())
                        .foregroundStyle(profileBadgeColor)
                }

                let displayButtons = appState.activeMappedButtons.isEmpty ? [MouseButton.button4, MouseButton.button5] : appState.activeMappedButtons
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                    spacing: 6
                ) {
                    ForEach(displayButtons) { button in
                        mappingBadge(
                            title: button.shortName,
                            action: appState.resolvedAction(for: button).action.shortDescription
                        )
                    }
                }
                .padding(.top, 2)
            }

            Divider()

            // Footer actions
            VStack(spacing: 6) {
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "settings")
                } label: {
                    HStack {
                        Image(systemName: "slider.horizontal.3")
                        Text("Open Settings & Live Tester…")
                        Spacer()
                    }
                }
                .buttonStyle(.borderless)

                Button {
                    appState.shutdown()
                    NSApp.terminate(nil)
                } label: {
                    HStack {
                        Image(systemName: "power")
                        Text("Quit SideClick")
                        Spacer()
                    }
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 290)
        .onAppear {
            appState.permissionManager.refresh()
        }
    }

    private func mappingBadge(title: String, action: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            Spacer()
            Text(action)
                .font(.caption.monospaced().weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
    }

    private var statusColor: Color {
        if !appState.permissionManager.isAccessibilityGranted {
            return .orange
        }
        if !appState.config.isEnabled {
            return .gray
        }
        if !appState.eventTapEngine.isTapActive {
            return .red
        }
        return .green
    }

    private var profileBadgeColor: Color {
        if !appState.config.isEnabled {
            return .secondary
        }
        if appState.config.forceGlobalOverride {
            return .orange
        }
        if appState.activeSourceLabel == "Default" {
            return .blue
        }
        return .green
    }
}
