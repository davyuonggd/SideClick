import Foundation
import IOKit
import IOKit.hid
import Observation
import SideClickCore

struct HIDLogEntry: Identifiable, Sendable {
    let id = UUID()
    let timestamp: Date
    let deviceID: String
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
    private static let selectedDeviceDefaultsKey = "SideClick.selectedLiveTesterDeviceID"
    private static let maxEntries = 80

    private(set) var isRunning: Bool = false
    private(set) var connectedMice: [DetectedMouseDevice] = []
    private(set) var selectedDeviceID: String? = nil
    private(set) var pressedHIDButtonsByDevice: [String: Set<UInt32>] = [:]
    private(set) var highestObservedButtonByDevice: [String: UInt32] = [:]
    private(set) var recentEvents: [HIDLogEntry] = []
    private(set) var lastError: String?

    @ObservationIgnored
    private var savedDeviceID: String?

    @ObservationIgnored
    private var primaryMouseDeviceIDs: Set<String> = []

    @ObservationIgnored
    private var connectedDeviceIDs: Set<String> = []

    @ObservationIgnored
    private var manager: IOHIDManager?

    init() {
        self.savedDeviceID = UserDefaults.standard.string(forKey: Self.selectedDeviceDefaultsKey)
    }

    var selectedDevice: DetectedMouseDevice? {
        guard let selectedDeviceID else { return nil }
        return connectedMice.first(where: { $0.id == selectedDeviceID })
    }

    var scopedPressedHIDButtons: Set<UInt32> {
        if let selectedDeviceID {
            return pressedHIDButtonsByDevice[selectedDeviceID] ?? []
        }
        return pressedHIDButtonsByDevice.values.reduce(into: Set<UInt32>()) { result, buttons in
            result.formUnion(buttons)
        }
    }

    var scopedRecentEvents: [HIDLogEntry] {
        guard let selectedDeviceID else { return recentEvents }
        return recentEvents.filter { $0.deviceID == selectedDeviceID }
    }

    var scopedDetectedButtonCount: Int {
        let highestObserved: Int
        if let selectedDeviceID {
            highestObserved = Int(highestObservedButtonByDevice[selectedDeviceID] ?? 0)
        } else {
            highestObserved = Int(highestObservedButtonByDevice.values.max() ?? 0)
        }

        return HIDDeviceDeduplicator.scopedButtonCount(
            devices: connectedMice,
            selectedDeviceID: selectedDeviceID,
            highestObservedForScope: highestObserved
        )
    }

    var maxDetectedButtonCount: Int {
        scopedDetectedButtonCount
    }

    func selectDevice(id: String?) {
        savedDeviceID = id
        if let id {
            UserDefaults.standard.set(id, forKey: Self.selectedDeviceDefaultsKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.selectedDeviceDefaultsKey)
        }
        selectedDeviceID = HIDDeviceDeduplicator.resolveSavedSelection(
            savedDeviceID: savedDeviceID,
            devices: connectedMice
        )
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
        pressedHIDButtonsByDevice.removeAll()
    }

    func clearLogs() {
        recentEvents.removeAll()
        pressedHIDButtonsByDevice.removeAll()
    }

    fileprivate func handleDevicesChanged() {
        guard let manager else { return }
        refreshDeviceList(manager)
    }

    fileprivate func recordButtonEvent(
        deviceID: String,
        deviceName: String,
        primaryUsagePage: UInt32,
        primaryUsage: UInt32,
        usage: UInt32,
        isPressed: Bool
    ) {
        guard connectedDeviceIDs.contains(deviceID) else { return }

        let isPrimaryMouse = primaryUsagePage == UInt32(kHIDPage_GenericDesktop)
            && primaryUsage == UInt32(kHIDUsage_GD_Mouse)
        if primaryMouseDeviceIDs.contains(deviceID) && !isPrimaryMouse {
            return
        }

        var buttons = pressedHIDButtonsByDevice[deviceID] ?? []
        if isPressed {
            buttons.insert(usage)
        } else {
            buttons.remove(usage)
        }
        pressedHIDButtonsByDevice[deviceID] = buttons

        let cappedUsage = min(usage, 32)
        if cappedUsage > (highestObservedButtonByDevice[deviceID] ?? 0) {
            highestObservedButtonByDevice[deviceID] = cappedUsage
        }

        let entry = HIDLogEntry(
            timestamp: Date(),
            deviceID: deviceID,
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
            primaryMouseDeviceIDs = []
            connectedDeviceIDs = []
            selectedDeviceID = nil
            return
        }

        let rawInterfaces = deviceSet
            .enumerated()
            .map { index, device -> RawHIDMouseInterface in
                let name = Self.productName(for: device)
                let buttonCount = Self.buttonCount(for: device)
                let vendorID = Self.intProperty(kIOHIDVendorIDKey, for: device)
                let productID = Self.intProperty(kIOHIDProductIDKey, for: device)
                let locationID = Self.intProperty(kIOHIDLocationIDKey, for: device)
                let primaryUsagePage = Self.uint32Property(kIOHIDPrimaryUsagePageKey, for: device)
                let primaryUsage = Self.uint32Property(kIOHIDPrimaryUsageKey, for: device)
                let usbInfo = Self.usbInterfaceInfo(for: device)
                return RawHIDMouseInterface(
                    vendorID: vendorID,
                    productID: productID,
                    locationID: locationID,
                    name: name,
                    primaryUsagePage: primaryUsagePage,
                    primaryUsage: primaryUsage,
                    buttonCount: buttonCount,
                    fallbackIndex: index,
                    usbInterfaceNumber: usbInfo.interfaceNumber,
                    usbInterface0IsKeyboard: usbInfo.interface0IsKeyboard
                )
            }

        primaryMouseDeviceIDs = Set(rawInterfaces.filter(\.isPrimaryMouseInterface).map(\.physicalDeviceID))
        connectedMice = HIDDeviceDeduplicator.deduplicate(rawInterfaces)
        connectedDeviceIDs = Set(connectedMice.map(\.id))
        selectedDeviceID = HIDDeviceDeduplicator.resolveSavedSelection(
            savedDeviceID: savedDeviceID,
            devices: connectedMice
        )
    }

    private static func usbInterfaceInfo(for device: IOHIDDevice) -> (interfaceNumber: Int?, interface0IsKeyboard: Bool) {
        let service = IOHIDDeviceGetService(device)
        guard service != 0 else { return (nil, false) }

        let parentSearchOpts = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        let interfaceNumber = (IORegistryEntrySearchCFProperty(
            service,
            kIOServicePlane,
            "bInterfaceNumber" as CFString,
            kCFAllocatorDefault,
            parentSearchOpts
        ) as? NSNumber)?.intValue

        guard let interfaceNumber, interfaceNumber != 0 else {
            return (interfaceNumber, false)
        }

        let usbDevice = findAncestor(of: service, conformingTo: "IOUSBHostDevice")
        guard usbDevice != 0 else { return (interfaceNumber, false) }
        defer { IOObjectRelease(usbDevice) }

        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(usbDevice, kIOServicePlane, &iterator) == KERN_SUCCESS else {
            return (interfaceNumber, false)
        }
        defer { IOObjectRelease(iterator) }

        var interface0IsKeyboard = false
        var child = IOIteratorNext(iterator)
        while child != 0 {
            defer {
                IOObjectRelease(child)
                child = IOIteratorNext(iterator)
            }

            guard let childIfNum = (IORegistryEntryCreateCFProperty(
                child,
                "bInterfaceNumber" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? NSNumber)?.intValue,
            childIfNum == 0 else {
                continue
            }

            let protocolValue = (IORegistryEntryCreateCFProperty(
                child,
                "bInterfaceProtocol" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? NSNumber)?.intValue

            if protocolValue == 1 {
                interface0IsKeyboard = true
                break
            }

            let childSearchOpts = IOOptionBits(kIORegistryIterateRecursively)
            let usagePage = (IORegistryEntrySearchCFProperty(
                child,
                kIOServicePlane,
                kIOHIDPrimaryUsagePageKey as CFString,
                kCFAllocatorDefault,
                childSearchOpts
            ) as? NSNumber)?.intValue
            let usage = (IORegistryEntrySearchCFProperty(
                child,
                kIOServicePlane,
                kIOHIDPrimaryUsageKey as CFString,
                kCFAllocatorDefault,
                childSearchOpts
            ) as? NSNumber)?.intValue

            if usagePage == kHIDPage_GenericDesktop && usage == kHIDUsage_GD_Keyboard {
                interface0IsKeyboard = true
                break
            }
        }

        return (interfaceNumber, interface0IsKeyboard)
    }

    private static func findAncestor(of entry: io_registry_entry_t, conformingTo className: String) -> io_registry_entry_t {
        var current = entry
        IOObjectRetain(current)
        while current != 0 {
            if IOObjectConformsTo(current, className) != 0 {
                return current
            }
            var parent: io_registry_entry_t = 0
            let status = IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent)
            IOObjectRelease(current)
            if status != KERN_SUCCESS {
                return 0
            }
            current = parent
        }
        return 0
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

    nonisolated fileprivate static func intProperty(_ key: String, for device: IOHIDDevice) -> Int {
        (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue ?? 0
    }

    nonisolated fileprivate static func uint32Property(_ key: String, for device: IOHIDDevice) -> UInt32 {
        (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.uint32Value ?? 0
    }

    nonisolated fileprivate static func deviceID(for device: IOHIDDevice) -> String {
        HIDDeviceDeduplicator.physicalDeviceID(
            vendorID: intProperty(kIOHIDVendorIDKey, for: device),
            productID: intProperty(kIOHIDProductIDKey, for: device),
            locationID: intProperty(kIOHIDLocationIDKey, for: device),
            name: productName(for: device)
        )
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
    let deviceID = HIDInspector.deviceID(for: device)
    let deviceName = HIDInspector.productName(for: device)
    let primaryUsagePage = HIDInspector.uint32Property(kIOHIDPrimaryUsagePageKey, for: device)
    let primaryUsage = HIDInspector.uint32Property(kIOHIDPrimaryUsageKey, for: device)

    let inspector = Unmanaged<HIDInspector>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated {
        inspector.recordButtonEvent(
            deviceID: deviceID,
            deviceName: deviceName,
            primaryUsagePage: primaryUsagePage,
            primaryUsage: primaryUsage,
            usage: usage,
            isPressed: isPressed
        )
    }
}
