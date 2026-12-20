import AppKit
import SideClickCore
import SwiftUI

struct KeyRecorderButton: View {
    let label: String
    @Binding var action: ButtonAction
    var isNewlyAdded: Bool = false
    var onActionConfigured: (() -> Void)? = nil

    @State private var isRecording = false
    @State private var keyMonitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(KeyCodeCatalog.presets) { preset in
                    Button {
                        stopRecording()
                        action = preset.action
                        onActionConfigured?()
                    } label: {
                        HStack {
                            Text(preset.title)
                            if !isNewlyAdded && preset.action == action {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text(isNewlyAdded ? "Select Action…" : action.displayName)
                    .foregroundStyle(isNewlyAdded ? .secondary : .primary)
                    .lineLimit(1)
                    .frame(minWidth: 118, maxWidth: .infinity, alignment: .leading)
            }
            .menuStyle(.borderlessButton)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(
                        isNewlyAdded ? Color.accentColor.opacity(0.75) : Color(nsColor: .separatorColor),
                        lineWidth: isNewlyAdded ? 1.5 : 1
                    )
            )
            .accessibilityLabel("\(label) preset")

            if isNewlyAdded {
                Text("or")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }

            if isRecording {
                Button {
                    stopRecording()
                } label: {
                    Text("Press Key…")
                        .font(.caption)
                        .frame(minWidth: 68)
                }
                .buttonStyle(.borderedProminent)
                .tint(.accentColor)
                .help("Press any key or shortcut (Esc to cancel)")
                .accessibilityLabel("Record key for \(label)")
            } else {
                Button {
                    startRecording()
                } label: {
                    Text("Record")
                        .font(.caption)
                        .frame(minWidth: 68)
                }
                .buttonStyle(.bordered)
                .tint(isNewlyAdded ? .accentColor : nil)
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(
                            isNewlyAdded ? Color.accentColor.opacity(0.75) : Color.clear,
                            lineWidth: 1.25
                        )
                )
                .help("Click to record a keyboard shortcut")
                .accessibilityLabel("Record key for \(label)")
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        stopRecording()
        isRecording = true

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            let keyCode = UInt16(event.keyCode)
            if keyCode == KeyCodeCatalog.escape {
                stopRecording()
                return nil
            }

            let keyLabel = KeyCodeCatalog.label(for: keyCode)
            if let modifierFlag = KeyCodeCatalog.modifierFlag(for: keyCode) {
                action = .modifierKey(keyCode: keyCode, modifier: modifierFlag, label: keyLabel)
            } else {
                var modifiers: ModifierFlags = []
                let flags = event.modifierFlags
                if flags.contains(.control) { modifiers.insert(.control) }
                if flags.contains(.option) { modifiers.insert(.option) }
                if flags.contains(.shift) { modifiers.insert(.shift) }
                if flags.contains(.command) { modifiers.insert(.command) }
                action = .key(keyCode: keyCode, modifiers: modifiers, label: keyLabel)
            }

            onActionConfigured?()
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        isRecording = false
    }
}
