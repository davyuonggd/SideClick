import AppKit
import SideClickCore
import SwiftUI

struct KeyRecorderButton: View {
    let label: String
    @Binding var action: ButtonAction

    @State private var isRecording = false
    @State private var keyMonitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(KeyCodeCatalog.presets) { preset in
                    Button {
                        stopRecording()
                        action = preset.action
                    } label: {
                        HStack {
                            Text(preset.title)
                            if preset.action == action {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text(action.displayName)
                    .lineLimit(1)
                    .frame(minWidth: 118, alignment: .leading)
            }
            .menuStyle(.borderlessButton)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
            )
            .accessibilityLabel("\(label) preset")

            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(isRecording ? "Press Key…" : "Record")
                    .font(.caption)
                    .frame(minWidth: 68)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)
            .accessibilityLabel("Record key for \(label)")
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
