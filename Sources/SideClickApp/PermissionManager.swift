import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import Observation

@MainActor
@Observable
final class PermissionManager {
    private(set) var isAccessibilityGranted: Bool = false
    private(set) var isInputMonitoringGranted: Bool = false

    @ObservationIgnored
    var onAccessibilityGranted: (() -> Void)?

    @ObservationIgnored
    private var pollTimer: Timer?

    init() {
        refresh()
    }

    func refresh() {
        let wasAccessibilityGranted = isAccessibilityGranted
        let axGranted = AXIsProcessTrusted()
        let inputGranted = CGPreflightListenEventAccess()

        isAccessibilityGranted = axGranted
        isInputMonitoringGranted = inputGranted

        if !wasAccessibilityGranted && axGranted {
            onAccessibilityGranted?()
        }

        if axGranted {
            stopPollingIfNotNeeded()
        }
    }

    func startPollingIfNeeded() {
        guard !isAccessibilityGranted else { return }
        guard pollTimer == nil else { return }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func stopPollingIfNotNeeded() {
        if isAccessibilityGranted {
            stopPolling()
        }
    }

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        refresh()
        startPollingIfNeeded()
    }

    func requestInputMonitoring() {
        _ = CGRequestListenEventAccess()
        refresh()
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
        startPollingIfNeeded()
    }

    func openInputMonitoringSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
