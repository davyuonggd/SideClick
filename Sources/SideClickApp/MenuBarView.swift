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
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("SideClick")
                        .font(.headline)
                    Text("(by DavyUongGD)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(appState.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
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
                    HStack(spacing: 5) {
                        Circle()
                            .fill(profileBadgeColor)
                            .frame(width: 6, height: 6)
                        Text(appState.activeSourceLabel)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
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
            VStack(spacing: 2) {
                MenuBarActionButton(
                    title: "Open Settings & Live Tester…",
                    systemImage: "slider.horizontal.3"
                ) {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "settings")
                }

                MenuBarActionButton(
                    title: "Buy Me a Coffee…",
                    systemImage: "cup.and.saucer"
                ) {
                    NSWorkspace.shared.open(AppLinks.buyMeACoffee)
                }
                .help("Support SideClick development (voluntary tip)")

                MenuBarActionButton(
                    title: "Quit SideClick",
                    systemImage: "power"
                ) {
                    appState.shutdown()
                    NSApp.terminate(nil)
                }
            }
            .padding(.horizontal, -8)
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
        if appState.activeSourceLabel == "Default" {
            return .blue
        }
        return .green
    }
}

private struct MenuBarActionButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .frame(width: 16, alignment: .center)
                Text(title)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(MenuBarActionButtonStyle(isHovered: isHovered))
        .onHover { isHovered = $0 }
        .onDisappear { isHovered = false }
    }
}

private struct MenuBarActionButtonStyle: ButtonStyle {
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isHovered ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        configuration.isPressed
                            ? Color.accentColor.opacity(0.85)
                            : (isHovered ? Color.accentColor : Color.clear)
                    )
            )
    }
}
