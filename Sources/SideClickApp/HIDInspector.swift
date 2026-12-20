import Foundation
import IOKit
import IOKit.hid
import Observation

struct DetectedMouseDevice: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let buttonCount: Int
}

struct HIDLogEntry: Identifiable, Sendable {
    let id = UUID()
    let timestamp: Date
    let deviceName: String
    let usage: UInt32
    let isPressed: Bool

    var buttonLabel: String {
        HIDInspector.label(for: usage)
    }
}

@MainActor
@Observable
final class HIDInspector {
    private(set) var isRunning: Bool = false
    private(set) var connectedMice: [DetectedMouseDevice] = []
    private(set) var pressedHIDButtons: Set<UInt32> = []
    private(set) var highestObservedButtonUsage: UInt32 = 5
    private(set) var recentEvents: [HIDLogEntry] = []
    private(set) var lastError: String?

    var maxDetectedButtonCount: Int {
        let maxCount = max(5, connectedMice.map(\.buttonCount).max() ?? 0, Int(highestObservedButtonUsage))
        return min(maxCount, 32)
    }

    nonisolated static func label(for usage: UInt32) -> String {
        switch usage {
        case 1: return "Btn 1 (Left)"
        case 2: return "Btn 2 (Right)"
        case 3: return "Btn 3 (Middle)"
        case 4: return "Btn 4 (M4)"
        case 5: return "Btn 5 (M5)"
        default: return "Btn \(usage) (M\(usage))"
        }
    }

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
        pressedHIDButtons.removeAll()
    }

    func clearLogs() {
        recentEvents.removeAll()
        pressedHIDButtons.removeAll()
    }

    fileprivate func handleDevicesChanged() {
        guard let manager else { return }
        refreshDeviceList(manager)
    }

    fileprivate func recordButtonEvent(deviceName: String, usage: UInt32, isPressed: Bool) {
        if isPressed {
            pressedHIDButtons.insert(usage)
        } else {
            pressedHIDButtons.remove(usage)
        }
        if usage > highestObservedButtonUsage {
            highestObservedButtonUsage = min(usage, 32)
        }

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

        let devices = deviceSet
            .enumerated()
            .map { index, device -> DetectedMouseDevice in
                let name = Self.productName(for: device)
                let buttonCount = Self.buttonCount(for: device)
                let location = (IOHIDDeviceGetProperty(device, kIOHIDLocationIDKey as CFString) as? NSNumber)?.intValue ?? index
                return DetectedMouseDevice(
                    id: "\(name)-\(location)-\(buttonCount)",
                    name: name,
                    buttonCount: buttonCount
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        connectedMice = devices
    }

    private static func buttonCount(for device: IOHIDDevice) -> Int {
        let matchDict: [String: Any] = [
            kIOHIDElementUsagePageKey: kHIDPage_Button
        ]
        guard let elements = IOHIDDeviceCopyMatchingElements(
            device,
            matchDict as CFDictionary,
            IOOptionBits(kIOHIDOptionsTypeNone)
        ) as? [IOHIDElement] else {
            return 0
        }

        var usages: Set<UInt32> = []
        var maxUsage: UInt32 = 0
        for element in elements {
            let usage = IOHIDElementGetUsage(element)
            if usage >= 1 && usage <= 64 {
                usages.insert(usage)
                if usage > maxUsage {
                    maxUsage = usage
                }
            }
        }
        return max(usages.count, Int(maxUsage))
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
