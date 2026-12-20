import Foundation

public struct RawHIDMouseInterface: Hashable, Sendable {
    public let vendorID: Int
    public let productID: Int
    public let locationID: Int
    public let name: String
    public let primaryUsagePage: UInt32
    public let primaryUsage: UInt32
    public let buttonCount: Int
    public let fallbackIndex: Int
    public let usbInterfaceNumber: Int?
    public let usbInterface0IsKeyboard: Bool

    public init(
        vendorID: Int,
        productID: Int,
        locationID: Int,
        name: String,
        primaryUsagePage: UInt32,
        primaryUsage: UInt32,
        buttonCount: Int,
        fallbackIndex: Int = 0,
        usbInterfaceNumber: Int? = nil,
        usbInterface0IsKeyboard: Bool = false
    ) {
        self.vendorID = vendorID
        self.productID = productID
        self.locationID = locationID
        self.name = name
        self.primaryUsagePage = primaryUsagePage
        self.primaryUsage = primaryUsage
        self.buttonCount = buttonCount
        self.fallbackIndex = fallbackIndex
        self.usbInterfaceNumber = usbInterfaceNumber
        self.usbInterface0IsKeyboard = usbInterface0IsKeyboard
    }

    public var isPrimaryMouseInterface: Bool {
        primaryUsagePage == 1 && primaryUsage == 2
    }

    public var physicalDeviceID: String {
        HIDDeviceDeduplicator.physicalDeviceID(
            vendorID: vendorID,
            productID: productID,
            locationID: locationID,
            name: name,
            fallbackIndex: fallbackIndex
        )
    }
}

public struct DetectedMouseDevice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let buttonCount: Int
    public let vendorID: Int
    public let productID: Int
    public let locationID: Int

    public init(
        id: String,
        name: String,
        buttonCount: Int,
        vendorID: Int = 0,
        productID: Int = 0,
        locationID: Int = 0
    ) {
        self.id = id
        self.name = name
        self.buttonCount = buttonCount
        self.vendorID = vendorID
        self.productID = productID
        self.locationID = locationID
    }

    public var vendorProductKey: String? {
        guard vendorID != 0 || productID != 0 else { return nil }
        return "\(vendorID)-\(productID)"
    }
}

public enum HIDDeviceDeduplicator {
    public static func physicalDeviceID(
        vendorID: Int,
        productID: Int,
        locationID: Int,
        name: String,
        fallbackIndex: Int = 0
    ) -> String {
        if vendorID != 0 || productID != 0 || locationID != 0 {
            return "\(vendorID)-\(productID)-\(locationID)"
        }
        return "\(name)-\(fallbackIndex)"
    }

    public static func deduplicate(_ interfaces: [RawHIDMouseInterface]) -> [DetectedMouseDevice] {
        let grouped = Dictionary(grouping: interfaces, by: \.physicalDeviceID)

        let devices: [DetectedMouseDevice] = grouped.compactMap { deviceID, group in
            guard let firstInGroup = group.first else { return nil }
            let primary = group.filter(\.isPrimaryMouseInterface)
            let relevant = primary.isEmpty ? group : primary

            let hasPrimaryMouseOnInterface0 = relevant.contains {
                $0.isPrimaryMouseInterface && $0.usbInterfaceNumber == 0
            }
            let isKeyboardVirtualMouse = !hasPrimaryMouseOnInterface0
                && relevant.contains(where: \.usbInterface0IsKeyboard)
            if isKeyboardVirtualMouse {
                return nil
            }

            let representative = relevant.first ?? firstInGroup
            let buttonCount = relevant.map(\.buttonCount).max() ?? 0
            let bestName = relevant.first(where: { !$0.name.isEmpty })?.name
                ?? group.first(where: { !$0.name.isEmpty })?.name
                ?? "HID Mouse"

            return DetectedMouseDevice(
                id: deviceID,
                name: bestName,
                buttonCount: buttonCount,
                vendorID: representative.vendorID,
                productID: representative.productID,
                locationID: representative.locationID
            )
        }

        return devices.sorted { lhs, rhs in
            let order = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if order != .orderedSame {
                return order == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    public static func resolveSavedSelection(
        savedDeviceID: String?,
        devices: [DetectedMouseDevice]
    ) -> String? {
        guard let savedDeviceID else { return nil }

        if devices.contains(where: { $0.id == savedDeviceID }) {
            return savedDeviceID
        }

        let parts = savedDeviceID.split(separator: "-")
        if parts.count == 3,
           let vid = Int(parts[0]),
           let pid = Int(parts[1]),
           Int(parts[2]) != nil,
           vid != 0 || pid != 0 {
            let vpKey = "\(vid)-\(pid)"
            let matches = devices.filter { $0.vendorProductKey == vpKey }
            if matches.count == 1 {
                return matches[0].id
            }
        }

        return nil
    }

    public static func scopedButtonCount(
        devices: [DetectedMouseDevice],
        selectedDeviceID: String?,
        highestObservedForScope: Int
    ) -> Int {
        if let selectedDeviceID,
           let device = devices.first(where: { $0.id == selectedDeviceID }) {
            return min(max(5, device.buttonCount, highestObservedForScope), 32)
        }

        let maxFromDevices = devices.map(\.buttonCount).max() ?? 0
        return min(max(5, maxFromDevices, highestObservedForScope), 32)
    }
}
