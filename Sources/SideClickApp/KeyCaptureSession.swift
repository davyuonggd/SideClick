import AppKit
import CoreGraphics
import Foundation
import IOKit
import IOKit.hid
import SideClickCore

@MainActor
final class KeyCaptureSession {
    private static weak var activeSession: KeyCaptureSession?

    private static let nxSysDefinedRawValue: UInt32 = 14
    private static let auxControlButtonsSubtype: Int16 = 8
    private static let auxKeyDownState = 0x0A
    private static let auxKeyUpState = 0x0B

    private static let consumerUsageMissionControl: UInt32 = 0x029F
    private static let consumerUsageAppExpose: UInt32 = 0x02A0

    private static let releaseSwallowTimeout: TimeInterval = 0.4
    private static let hidBackupDelay: TimeInterval = 0.025

    private(set) var isGlobalCaptureActive: Bool = false

    private var onCaptured: ((ButtonAction) -> Void)?
    private var onCancel: (() -> Void)?

    private var eventTap: CFMachPort?
    private var eventTapSource: CFRunLoopSource?
    private var hidManager: IOHIDManager?
    private var localMonitor: Any?

    private var isCapturing: Bool = false
    private var isSwallowingRelease: Bool = false
    private var swallowKeyUpCode: UInt16?
    private var swallowAuxKeyCode: UInt32?

    private var releaseTimer: DispatchWorkItem?
    private var pendingHIDWorkItem: DispatchWorkItem?
    private var selfRetain: KeyCaptureSession?

    func start(
        onCaptured: @escaping (ButtonAction) -> Void,
        onCancel: @escaping () -> Void
    ) {
        if let existing = Self.activeSession, existing !== self {
            existing.cancel()
        }
        teardownAll()

        self.onCaptured = onCaptured
        self.onCancel = onCancel
        self.isCapturing = true
        self.isSwallowingRelease = false
        self.swallowKeyUpCode = nil
        self.swallowAuxKeyCode = nil
        Self.activeSession = self

        let tapStarted = startGlobalEventTap()
        isGlobalCaptureActive = tapStarted

        startConsumerHIDBackup()

        if !tapStarted {
            startLocalFallbackMonitor()
        }
    }

    func cancel() {
        let cancelCallback = isCapturing ? onCancel : nil
        teardownAll()
        cancelCallback?()
    }

    private func startGlobalEventTap() -> Bool {
        let eventMask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << UInt64(Self.nxSysDefinedRawValue))

        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        var port = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: keyCaptureEventTapCallback,
            userInfo: userInfo
        )

        if port == nil {
            port = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: eventMask,
                callback: keyCaptureEventTapCallback,
                userInfo: userInfo
            )
        }

        guard let machPort = port,
              let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, machPort, 0) else {
            return false
        }

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: machPort, enable: true)

        eventTap = machPort
        eventTapSource = source
        return true
    }

    private func startConsumerHIDBackup() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matchDict: [String: Any] = [
            kIOHIDDeviceUsagePageKey: kHIDPage_Consumer
        ]
        IOHIDManagerSetDeviceMatching(manager, matchDict as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputValueCallback(manager, keyCaptureConsumerHIDCallback, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)

        let status = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard status == kIOReturnSuccess else {
            IOHIDManagerRegisterInputValueCallback(manager, nil, nil)
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            return
        }

        hidManager = manager
    }

    private func startLocalFallbackMonitor() {
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.isCapturing else { return event }
            if event.isARepeat { return nil }

            let keyCode = UInt16(event.keyCode)
            if keyCode == KeyCodeCatalog.escape {
                self.cancel()
                return nil
            }
            if KeyCodeCatalog.modifierFlag(for: keyCode) != nil {
                return event
            }

            let modifiers = Self.modifiers(from: event.modifierFlags)
            let matched = SymbolicHotkeyMatcher.matchCurrentSystemAction(keyCode: keyCode, modifiers: modifiers)
            let action = KeyCodeCatalog.recordedAction(
                forKeyCode: keyCode,
                modifiers: modifiers,
                matchedSystemAction: matched
            )
            let capturedCallback = self.onCaptured
            self.teardownAll()
            capturedCallback?(action)
            return nil
        }
    }

    fileprivate func handleTapEvent(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port = eventTap {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            return false
        }

        if isSwallowingRelease {
            if type == .keyUp {
                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                if let expected = swallowKeyUpCode, keyCode == expected {
                    teardownAll()
                    return true
                }
            } else if type == .keyDown {
                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                if let expected = swallowKeyUpCode, keyCode == expected {
                    return true
                }
            } else if type.rawValue == Self.nxSysDefinedRawValue,
                      let aux = Self.auxKeyInfo(from: event),
                      let expected = swallowAuxKeyCode,
                      aux.keyCode == expected {
                if aux.keyState == Self.auxKeyUpState {
                    teardownAll()
                }
                return true
            }
            return false
        }

        guard isCapturing else {
            return false
        }

        if type == .keyDown {
            if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
                return false
            }

            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if KeyCodeCatalog.modifierFlag(for: keyCode) != nil {
                return false
            }

            if keyCode == KeyCodeCatalog.escape {
                let cancelCallback = onCancel
                beginSwallowRelease(keyUpCode: keyCode, auxKeyCode: nil)
                cancelCallback?()
                return true
            }

            let modifiers = Self.modifiers(from: event.flags)
            let matched = SymbolicHotkeyMatcher.matchCurrentSystemAction(keyCode: keyCode, modifiers: modifiers)
            let action = KeyCodeCatalog.recordedAction(
                forKeyCode: keyCode,
                modifiers: modifiers,
                matchedSystemAction: matched
            )
            let capturedCallback = onCaptured
            beginSwallowRelease(keyUpCode: keyCode, auxKeyCode: nil)
            capturedCallback?(action)
            return true
        }

        if type.rawValue == Self.nxSysDefinedRawValue,
           let aux = Self.auxKeyInfo(from: event),
           aux.keyCode == UInt32(KeyCodeCatalog.missionControl),
           aux.keyState == Self.auxKeyDownState {
            let capturedCallback = onCaptured
            beginSwallowRelease(keyUpCode: nil, auxKeyCode: aux.keyCode)
            capturedCallback?(.missionControl)
            return true
        }

        return false
    }

    fileprivate func handleConsumerHIDAction(_ action: ButtonAction) {
        guard isCapturing else { return }

        pendingHIDWorkItem?.cancel()
        pendingHIDWorkItem = nil

        if isGlobalCaptureActive {
            let workItem = DispatchWorkItem { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.isCapturing else { return }
                    let capturedCallback = self.onCaptured
                    self.teardownAll()
                    capturedCallback?(action)
                }
            }
            pendingHIDWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hidBackupDelay, execute: workItem)
        } else {
            let capturedCallback = onCaptured
            teardownAll()
            capturedCallback?(action)
        }
    }

    private func beginSwallowRelease(keyUpCode: UInt16?, auxKeyCode: UInt32?) {
        isCapturing = false
        isSwallowingRelease = true
        swallowKeyUpCode = keyUpCode
        swallowAuxKeyCode = auxKeyCode
        onCaptured = nil
        onCancel = nil

        pendingHIDWorkItem?.cancel()
        pendingHIDWorkItem = nil
        teardownHIDManager()
        teardownLocalMonitor()

        if Self.activeSession === self {
            Self.activeSession = nil
        }

        // Retain briefly so the matching keyUp can be swallowed even after UI resets.
        selfRetain = self

        releaseTimer?.cancel()
        let timer = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.teardownAll()
            }
        }
        releaseTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseSwallowTimeout, execute: timer)
    }

    private func teardownAll() {
        isCapturing = false
        isSwallowingRelease = false
        swallowKeyUpCode = nil
        swallowAuxKeyCode = nil
        isGlobalCaptureActive = false

        releaseTimer?.cancel()
        releaseTimer = nil
        pendingHIDWorkItem?.cancel()
        pendingHIDWorkItem = nil

        teardownEventTap()
        teardownHIDManager()
        teardownLocalMonitor()

        onCaptured = nil
        onCancel = nil

        if Self.activeSession === self {
            Self.activeSession = nil
        }

        selfRetain = nil
    }

    private func teardownEventTap() {
        if let port = eventTap {
            CGEvent.tapEnable(tap: port, enable: false)
        }
        if let source = eventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            eventTapSource = nil
        }
        if let port = eventTap {
            CFMachPortInvalidate(port)
            eventTap = nil
        }
    }

    private func teardownHIDManager() {
        guard let manager = hidManager else { return }
        IOHIDManagerRegisterInputValueCallback(manager, nil, nil)
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        hidManager = nil
    }

    private func teardownLocalMonitor() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    private static func modifiers(from flags: CGEventFlags) -> ModifierFlags {
        var result: ModifierFlags = []
        if flags.contains(.maskControl) { result.insert(.control) }
        if flags.contains(.maskAlternate) { result.insert(.option) }
        if flags.contains(.maskShift) { result.insert(.shift) }
        if flags.contains(.maskCommand) { result.insert(.command) }
        return result
    }

    private static func modifiers(from flags: NSEvent.ModifierFlags) -> ModifierFlags {
        var result: ModifierFlags = []
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.command) { result.insert(.command) }
        return result
    }

    private static func auxKeyInfo(from event: CGEvent) -> (keyCode: UInt32, keyState: Int)? {
        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.subtype.rawValue == auxControlButtonsSubtype else {
            return nil
        }
        let data1 = nsEvent.data1
        let keyCode = UInt32((data1 & 0xFFFF0000) >> 16)
        let keyState = (data1 & 0x0000FF00) >> 8
        return (keyCode, keyState)
    }

    nonisolated fileprivate static func action(forConsumerUsage usage: UInt32) -> ButtonAction? {
        switch usage {
        case consumerUsageMissionControl:
            return .missionControl
        case consumerUsageAppExpose:
            return .appExpose
        default:
            return nil
        }
    }
}

private func keyCaptureEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let session = Unmanaged<KeyCaptureSession>.fromOpaque(userInfo).takeUnretainedValue()
    let eventAddress = UInt(bitPattern: Unmanaged.passUnretained(event).toOpaque())
    let shouldConsume = MainActor.assumeIsolated {
        guard let eventPointer = UnsafeMutableRawPointer(bitPattern: eventAddress) else {
            return false
        }
        let mainEvent = Unmanaged<CGEvent>.fromOpaque(eventPointer).takeUnretainedValue()
        return session.handleTapEvent(type: type, event: mainEvent)
    }
    return shouldConsume ? nil : Unmanaged.passUnretained(event)
}

private func keyCaptureConsumerHIDCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    value: IOHIDValue
) {
    guard let context else { return }
    guard IOHIDValueGetIntegerValue(value) != 0 else { return }

    let element = IOHIDValueGetElement(value)
    guard IOHIDElementGetUsagePage(element) == kHIDPage_Consumer else { return }

    let usage = IOHIDElementGetUsage(element)
    guard let action = KeyCaptureSession.action(forConsumerUsage: usage) else { return }

    let session = Unmanaged<KeyCaptureSession>.fromOpaque(context).takeUnretainedValue()
    MainActor.assumeIsolated {
        session.handleConsumerHIDAction(action)
    }
}
