import AppKit
import SideClickCore
import SwiftUI

struct KeyRecorderButton: View {
    let label: String
    @Binding var action: ButtonAction
    var isNewlyAdded: Bool = false
    var onActionConfigured: (() -> Void)? = nil
    var onRecordingChange: ((Bool) -> Void)? = nil

    @State private var isRecording = false
    @State private var isGlobalCaptureActive = true
    @State private var captureSession: KeyCaptureSession?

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
                        isNewlyAdded ? Color.primary.opacity(0.28) : Color(nsColor: .separatorColor),
                        lineWidth: 1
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
                .help(
                    isGlobalCaptureActive
                        ? "Press any key or shortcut (Esc to cancel)"
                        : "Press a key (grant Accessibility & Input Monitoring in Permissions to capture macOS system hotkeys like Mission Control)"
                )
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
        let session = KeyCaptureSession()
        captureSession = session
        setRecording(true)

        session.start(
            onCaptured: { capturedAction in
                action = capturedAction
                onActionConfigured?()
                setRecording(false)
                if captureSession === session {
                    captureSession = nil
                }
            },
            onCancel: {
                setRecording(false)
                if captureSession === session {
                    captureSession = nil
                }
            }
        )

        isGlobalCaptureActive = session.isGlobalCaptureActive
    }

    private func stopRecording() {
        let session = captureSession
        captureSession = nil
        setRecording(false)
        session?.cancel()
    }

    private func setRecording(_ value: Bool) {
        let changed = isRecording != value
        isRecording = value
        if changed {
            onRecordingChange?(value)
        }
    }
}
