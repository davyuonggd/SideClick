import AppKit
import Foundation
import Observation
import SideClickCore

@MainActor
@Observable
final class ActiveAppMonitor {
    private(set) var frontmostApp: FrontmostAppInfo?
    private(set) var runningApps: [FrontmostAppInfo] = []

    @ObservationIgnored
    var onFrontmostAppChange: ((FrontmostAppInfo?) -> Void)?

    @ObservationIgnored
    private var observers: [NSObjectProtocol] = []

    init() {
        updateFrontmostApp()
        refreshRunningApps()
        subscribeToWorkspaceNotifications()
    }

    func start() {
        if observers.isEmpty {
            subscribeToWorkspaceNotifications()
        }
        updateFrontmostApp()
        refreshRunningApps()
    }

    func stop() {
        let center = NSWorkspace.shared.notificationCenter
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
    }

    func refreshRunningApps() {
        let ownBundleID = Bundle.main.bundleIdentifier
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .filter { $0.bundleIdentifier != ownBundleID }
            .map { Self.makeInfo(from: $0) }
            .sorted { $0.displayTitle.localizedCaseInsensitiveCompare($1.displayTitle) == .orderedAscending }
        runningApps = apps
    }

    private func subscribeToWorkspaceNotifications() {
        let center = NSWorkspace.shared.notificationCenter

        let activateObserver = center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor [weak self] in
                if let app {
                    let info = Self.makeInfo(from: app)
                    self?.frontmostApp = info
                    self?.onFrontmostAppChange?(info)
                } else {
                    self?.updateFrontmostApp()
                }
            }
        }

        let launchObserver = center.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshRunningApps()
            }
        }

        let terminateObserver = center.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshRunningApps()
                self?.updateFrontmostApp()
            }
        }

        observers = [activateObserver, launchObserver, terminateObserver]
    }

    private func updateFrontmostApp() {
        if let app = NSWorkspace.shared.frontmostApplication {
            let info = Self.makeInfo(from: app)
            frontmostApp = info
            onFrontmostAppChange?(info)
        } else {
            frontmostApp = nil
            onFrontmostAppChange?(nil)
        }
    }

    private static func makeInfo(from app: NSRunningApplication) -> FrontmostAppInfo {
        let localized = app.localizedName ?? ""
        let execName = app.executableURL?.deletingPathExtension().lastPathComponent ?? localized
        return FrontmostAppInfo(
            bundleIdentifier: app.bundleIdentifier,
            processName: execName,
            localizedName: localized
        )
    }
}
