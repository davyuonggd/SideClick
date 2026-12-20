import Foundation
import IOKit
import IOKit.hid
import Observation

struct HIDLogEntry: Identifiable, Sendable {
    let id = UUID()
    let timestamp: Date
    let deviceName: String
    let usage: UInt32
    let isPressed: Bool
}

@MainActor
@Observable
final class HIDInspector {
    private(set) var isRunning: Bool = false
    private(set) var connectedMice: [String] = []
    private(set) var recentEvents: [HIDLogEntry] = []
    private(set) var lastError: String?

    @ObservationIgnored
    private var manager: IOHIDManager?

    private static let maxEntries = 40

    func start() {
        guard !isRunning else { return }
        lastError = nil

        let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matchDict: [String: Any] = [
            kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse
        ]
        IOHIDManagerSetDeviceMatching(hidManager, matchDict as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, hidDeviceMatchingCallback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, hidDeviceRemovalCallback, context)
        IOHIDManagerRegisterInputValueCallback(hidManager, hidInputValueCallback, context)
        IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

        let result = IOHIDManagerOpen(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))
        if result != kIOReturnSuccess {
            lastError = "Read-only HID observer could not open (code \(result)). Input Monitoring permission may be needed for raw HID readout."
            IOHIDManagerUnscheduleFromRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            return
        }

        manager = hidManager
        isRunning = true
        refreshDeviceList(hidManager)
    }

    func stop() {
        guard let hidManager = manager else {
            isRunning = false
            return
        }

        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, nil, nil)
        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, nil, nil)
        IOHIDManagerRegisterInputValueCallback(hidManager, nil, nil)
        IOHIDManagerUnscheduleFromRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))

        manager = nil
        isRunning = false
    }

    func clearLogs() {
        recentEvents.removeAll()
    }

    fileprivate func handleDevicesChanged() {
        guard let manager else { return }
        refreshDeviceList(manager)
    }

    fileprivate func recordButtonEvent(deviceName: String, usage: UInt32, isPressed: Bool) {
        let entry = HIDLogEntry(
            timestamp: Date(),
            deviceName: deviceName,
            usage: usage,
            isPressed: isPressed
        )

        recentEvents.insert(entry, at: 0)
        if recentEvents.count > Self.maxEntries {
            recentEvents.removeLast(recentEvents.count - Self.maxEntries)
        }
    }

    private func refreshDeviceList(_ hidManager: IOHIDManager) {
        guard let deviceSet = IOHIDManagerCopyDevices(hidManager) as? Set<IOHIDDevice> else {
            connectedMice = []
            return
        }

        let names = deviceSet
            .map { Self.productName(for: $0) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        connectedMice = names
    }

    nonisolated fileprivate static func productName(for device: IOHIDDevice) -> String {
        if let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String,
           !name.isEmpty {
            return name
        }
        return "HID Mouse"
    }
}

private func hidDeviceMatchingCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    device: IOHIDDevice
) {
    guard let context else { return }
    let inspector = Unmanaged<HIDInspector>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated {
        inspector.handleDevicesChanged()
    }
}

private func hidDeviceRemovalCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    device: IOHIDDevice
) {
    guard let context else { return }
    let inspector = Unmanaged<HIDInspector>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated {
        inspector.handleDevicesChanged()
    }
}

private func hidInputValueCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    value: IOHIDValue
) {
    guard let context else { return }

    let element = IOHIDValueGetElement(value)
    let usagePage = IOHIDElementGetUsagePage(element)
    guard usagePage == kHIDPage_Button else { return }

    let usage = IOHIDElementGetUsage(element)
    guard usage >= 1 else { return }

    let isPressed = IOHIDValueGetIntegerValue(value) != 0
    let device = IOHIDElementGetDevice(element)
    let deviceName = HIDInspector.productName(for: device)

    let inspector = Unmanaged<HIDInspector>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated {
        inspector.recordButtonEvent(deviceName: deviceName, usage: usage, isPressed: isPressed)
    }
}
