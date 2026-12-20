import CoreGraphics
import Foundation
import Observation
import SideClickCore

struct TelemetryEvent: Identifiable, Sendable {
    let id = UUID()
    let timestamp: Date
    let button: MouseButton
    let isDown: Bool
    let actionDescription: String
    let sourceLabel: String
    let consumed: Bool
}

@MainActor
@Observable
final class EventTapEngine {
    private(set) var isTapActive: Bool = false
    private(set) var tapLocationLabel: String = "Inactive"
    private(set) var lastError: String?
    private(set) var pressedButtons: Set<MouseButton> = []
    private(set) var isCapturingButton: Bool = false
    private(set) var recentEvents: [TelemetryEvent] = []

    @ObservationIgnored
    private var buttonCaptureHandler: (@MainActor (MouseButton) -> Void)?

    @ObservationIgnored
    private let sharedState: SharedTapState

    @ObservationIgnored
    private var tapThread: Thread?

    @ObservationIgnored
    private var tapRunLoop: CFRunLoop?

    @ObservationIgnored
    private var activeMachPort: CFMachPort?

    @ObservationIgnored
    private var activeRunLoopSource: CFRunLoopSource?

    private static let maxRecentEvents = 60

    init(initialConfig: AppConfiguration) {
        self.sharedState = SharedTapState(config: initialConfig)
        self.sharedState.onTelemetry = { [weak self] event in
            Task { @MainActor [weak self] in
                self?.recordTelemetry(event)
            }
        }
    }

    func updateConfig(_ config: AppConfiguration) {
        let eventsToRelease = sharedState.updateConfig(config)
        for event in eventsToRelease {
            EventSynthesizer.post(event)
        }
    }

    func updateFrontmostApp(_ app: FrontmostAppInfo?) {
        sharedState.updateFrontmostApp(app)
    }

    func setTesterActive(_ active: Bool) {
        sharedState.setTesterActive(active)
    }

    func beginButtonCapture(onCaptured: @escaping @MainActor (MouseButton) -> Void) {
        buttonCaptureHandler = onCaptured
        isCapturingButton = true
        sharedState.setButtonCaptureHandler { [weak self] button in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let handler = self.buttonCaptureHandler
                self.buttonCaptureHandler = nil
                self.isCapturingButton = false
                handler?(button)
            }
        }
    }

    func cancelButtonCapture() {
        buttonCaptureHandler = nil
        isCapturingButton = false
        sharedState.setButtonCaptureHandler(nil)
    }

    func clearTelemetry() {
        recentEvents.removeAll()
        pressedButtons.removeAll()
    }

    func start() {
        guard tapThread == nil else { return }
        lastError = nil

        let readySemaphore = DispatchSemaphore(value: 0)
        let startupResult = StartupResultBox()
        let stateBox = sharedState

        let thread = Thread { [weak self] in
            let eventMask: CGEventMask =
                (1 << CGEventType.otherMouseDown.rawValue) |
                (1 << CGEventType.otherMouseUp.rawValue)

            let userInfo = Unmanaged.passUnretained(stateBox).toOpaque()

            var chosenLocation = "HID"
            var port = CGEvent.tapCreate(
                tap: .cghidEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: eventMask,
                callback: sideClickEventTapCallback,
                userInfo: userInfo
            )

            if port == nil {
                chosenLocation = "Session"
                port = CGEvent.tapCreate(
                    tap: .cgSessionEventTap,
                    place: .headInsertEventTap,
                    options: .defaultTap,
                    eventsOfInterest: eventMask,
                    callback: sideClickEventTapCallback,
                    userInfo: userInfo
                )
            }

            guard let machPort = port,
                  let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, machPort, 0) else {
                startupResult.set(error: "Could not create CGEventTap. Grant Accessibility permission in System Settings.")
                readySemaphore.signal()
                return
            }

            stateBox.setMachPort(machPort)

            let currentRunLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(currentRunLoop, runLoopSource, .commonModes)
            CGEvent.tapEnable(tap: machPort, enable: true)

            startupResult.set(
                runLoop: currentRunLoop,
                machPort: machPort,
                source: runLoopSource,
                locationLabel: chosenLocation
            )
            readySemaphore.signal()

            CFRunLoopRun()

            CFRunLoopRemoveSource(currentRunLoop, runLoopSource, .commonModes)
            CFMachPortInvalidate(machPort)
            stateBox.setMachPort(nil)

            Task { @MainActor [weak self] in
                self?.isTapActive = false
                self?.tapLocationLabel = "Inactive"
            }
        }

        thread.name = "com.local.SideClick.EventTap"
        thread.qualityOfService = .userInteractive
        self.tapThread = thread
        thread.start()

        readySemaphore.wait()

        if let error = startupResult.error {
            self.tapThread = nil
            self.isTapActive = false
            self.tapLocationLabel = "Inactive"
            self.lastError = error
        } else {
            self.tapRunLoop = startupResult.runLoop
            self.activeMachPort = startupResult.machPort
            self.activeRunLoopSource = startupResult.source
            self.tapLocationLabel = startupResult.locationLabel
            self.isTapActive = true
            self.lastError = nil
        }
    }

    func stop() {
        cancelButtonCapture()
        let eventsToRelease = sharedState.releaseAll()
        for event in eventsToRelease {
            EventSynthesizer.post(event)
        }

        if let machPort = activeMachPort {
            CGEvent.tapEnable(tap: machPort, enable: false)
        }
        if let runLoop = tapRunLoop {
            CFRunLoopStop(runLoop)
        }

        tapThread = nil
        tapRunLoop = nil
        activeMachPort = nil
        activeRunLoopSource = nil
        isTapActive = false
        tapLocationLabel = "Inactive"
        pressedButtons.removeAll()
    }

    func restart() {
        stop()
        start()
    }

    private func recordTelemetry(_ event: TelemetryEvent) {
        if event.isDown {
            pressedButtons.insert(event.button)
        } else {
            pressedButtons.remove(event.button)
        }

        recentEvents.insert(event, at: 0)
        if recentEvents.count > Self.maxRecentEvents {
            recentEvents.removeLast(recentEvents.count - Self.maxRecentEvents)
        }
    }
}

private final class StartupResultBox: @unchecked Sendable {
    private let lock = NSLock()
    var runLoop: CFRunLoop?
    var machPort: CFMachPort?
    var source: CFRunLoopSource?
    var locationLabel: String = "Inactive"
    var error: String?

    func set(error: String) {
        lock.lock()
        defer { lock.unlock() }
        self.error = error
    }

    func set(runLoop: CFRunLoop?, machPort: CFMachPort?, source: CFRunLoopSource?, locationLabel: String) {
        lock.lock()
        defer { lock.unlock() }
        self.runLoop = runLoop
        self.machPort = machPort
        self.source = source
        self.locationLabel = locationLabel
    }
}

private final class SharedTapState: @unchecked Sendable {
    private let lock = NSLock()
    private var config: AppConfiguration
    private var frontmostApp: FrontmostAppInfo?
    private var holdTracker = HoldStateTracker()
    private var isTesterActive: Bool = false
    private var machPort: CFMachPort?
    private var buttonCaptureCallback: (@Sendable (MouseButton) -> Void)?
    private var capturedButtonNumber: Int64?

    var onTelemetry: (@Sendable (TelemetryEvent) -> Void)?

    init(config: AppConfiguration) {
        self.config = config
    }

    func setButtonCaptureHandler(_ handler: (@Sendable (MouseButton) -> Void)?) {
        lock.lock()
        defer { lock.unlock() }
        self.buttonCaptureCallback = handler
        if handler == nil {
            self.capturedButtonNumber = nil
        }
    }

    func setMachPort(_ port: CFMachPort?) {
        lock.lock()
        defer { lock.unlock() }
        self.machPort = port
    }

    func getMachPort() -> CFMachPort? {
        lock.lock()
        defer { lock.unlock() }
        return machPort
    }

    func updateConfig(_ newConfig: AppConfiguration) -> [SyntheticEvent] {
        lock.lock()
        defer { lock.unlock() }
        let wasEnabled = config.isEnabled
        config = newConfig
        if wasEnabled && !newConfig.isEnabled {
            return holdTracker.releaseAll()
        }
        return []
    }

    func updateFrontmostApp(_ app: FrontmostAppInfo?) {
        lock.lock()
        defer { lock.unlock() }
        frontmostApp = app
    }

    func setTesterActive(_ active: Bool) {
        lock.lock()
        defer { lock.unlock() }
        isTesterActive = active
    }

    func releaseAll() -> [SyntheticEvent] {
        lock.lock()
        defer { lock.unlock() }
        return holdTracker.releaseAll()
    }

    struct TapDecision {
        let shouldConsume: Bool
        let syntheticEvent: SyntheticEvent?
        let telemetry: TelemetryEvent?
        let capturedButton: MouseButton?
        let captureCallback: (@Sendable (MouseButton) -> Void)?
    }

    func handleMouseEvent(button: MouseButton, isDown: Bool) -> TapDecision {
        lock.lock()
        let currentConfig = config
        let currentApp = frontmostApp
        let testerActive = isTesterActive

        // Handle one-shot button capture before normal mapping
        if isDown, let callback = buttonCaptureCallback {
            buttonCaptureCallback = nil
            capturedButtonNumber = button.cgButtonNumber
            lock.unlock()

            let telemetry: TelemetryEvent? = testerActive ? TelemetryEvent(
                timestamp: Date(),
                button: button,
                isDown: true,
                actionDescription: "Captured for Profile",
                sourceLabel: "Button Capture",
                consumed: true
            ) : nil

            return TapDecision(
                shouldConsume: true,
                syntheticEvent: nil,
                telemetry: telemetry,
                capturedButton: button,
                captureCallback: callback
            )
        }

        if !isDown, capturedButtonNumber == button.cgButtonNumber {
            capturedButtonNumber = nil
            lock.unlock()

            let telemetry: TelemetryEvent? = testerActive ? TelemetryEvent(
                timestamp: Date(),
                button: button,
                isDown: false,
                actionDescription: "Consumed (Capture Release)",
                sourceLabel: "Button Capture",
                consumed: true
            ) : nil

            return TapDecision(
                shouldConsume: true,
                syntheticEvent: nil,
                telemetry: telemetry,
                capturedButton: nil,
                captureCallback: nil
            )
        }

        let transition: HoldTransition
        let actionDescription: String
        let sourceLabel: String

        if isDown {
            let resolved = ProfileResolver.resolve(
                button: button,
                config: currentConfig,
                frontmostApp: currentApp
            )
            transition = holdTracker.mouseDown(buttonNumber: button.cgButtonNumber, action: resolved.action)
            actionDescription = resolved.action.displayName
            sourceLabel = resolved.sourceLabel
        } else {
            transition = holdTracker.mouseUp(buttonNumber: button.cgButtonNumber)
            if let synthetic = transition.syntheticEvent {
                actionDescription = Self.describe(synthetic)
                sourceLabel = "Release"
            } else if transition.shouldConsume {
                actionDescription = "Consumed (Release)"
                sourceLabel = "Swipe Release"
            } else {
                actionDescription = "Pass Through"
                sourceLabel = ProfileResolver.activeSourceLabel(config: currentConfig, frontmostApp: currentApp)
            }
        }
        lock.unlock()

        let telemetry: TelemetryEvent?
        if testerActive {
            telemetry = TelemetryEvent(
                timestamp: Date(),
                button: button,
                isDown: isDown,
                actionDescription: actionDescription,
                sourceLabel: sourceLabel,
                consumed: transition.shouldConsume
            )
        } else {
            telemetry = nil
        }

        return TapDecision(
            shouldConsume: transition.shouldConsume,
            syntheticEvent: transition.syntheticEvent,
            telemetry: telemetry,
            capturedButton: nil,
            captureCallback: nil
        )
    }

    private static func describe(_ event: SyntheticEvent) -> String {
        switch event {
        case let .key(keyCode, modifiers, _):
            return "\(modifiers.displayPrefix)\(KeyCodeCatalog.label(for: keyCode))"
        case let .modifier(keyCode, _, _):
            return "\(KeyCodeCatalog.label(for: keyCode)) (Release)"
        case .navigationSwipe(.back):
            return "Universal Back (Swipe)"
        case .navigationSwipe(.forward):
            return "Universal Forward (Swipe)"
        }
    }
}

private enum EventSynthesizer {
    private static let modifierMask: CGEventFlags = [
        .maskShift,
        .maskControl,
        .maskAlternate,
        .maskCommand
    ]

    static func post(_ synthetic: SyntheticEvent) {
        let source = CGEventSource(stateID: .hidSystemState)
        let currentFlags = CGEventSource.flagsState(.hidSystemState).intersection(modifierMask)

        switch synthetic {
        case let .key(keyCode, modifiers, isDown):
            guard let event = CGEvent(
                keyboardEventSource: source,
                virtualKey: CGKeyCode(keyCode),
                keyDown: isDown
            ) else { return }

            let combinedFlags = currentFlags.union(modifiers.cgEventFlags)
            event.flags = combinedFlags
            event.post(tap: .cghidEventTap)

        case let .modifier(keyCode, modifier, isDown):
            guard let event = CGEvent(
                keyboardEventSource: source,
                virtualKey: CGKeyCode(keyCode),
                keyDown: isDown
            ) else { return }

            event.type = .flagsChanged
            var updatedFlags = currentFlags
            if isDown {
                updatedFlags.insert(modifier.cgEventFlags)
            } else {
                updatedFlags.remove(modifier.cgEventFlags)
            }
            event.flags = updatedFlags
            event.post(tap: .cghidEventTap)

        case let .navigationSwipe(direction):
            postNavigationSwipe(direction)
        }
    }

    private static func postNavigationSwipe(_ direction: SwipeDirection) {
        guard let eventTypeField = CGEventField(rawValue: 55),
              let hidTypeField = CGEventField(rawValue: 110),
              let swipeMaskField = CGEventField(rawValue: 115),
              let phaseField = CGEventField(rawValue: 132),
              let beganEvent = CGEvent(source: nil),
              let endedEvent = CGEvent(source: nil) else {
            return
        }

        let nsGestureEventType: Int64 = 29       // NSEvent.EventType.gesture
        let hidNavigationSwipeType: Int64 = 16   // kIOHIDEventTypeNavigationSwipe
        let phaseBegan: Int64 = 1                // kIOHIDEventPhaseBegan
        let phaseEnded: Int64 = 4                // kIOHIDEventPhaseEnded
        let swipeMask: Int64 = (direction == .back) ? 0x04 : 0x08 // left/back vs right/forward

        beganEvent.setIntegerValueField(eventTypeField, value: nsGestureEventType)
        beganEvent.setIntegerValueField(hidTypeField, value: hidNavigationSwipeType)
        beganEvent.setIntegerValueField(phaseField, value: phaseBegan)

        endedEvent.setIntegerValueField(eventTypeField, value: nsGestureEventType)
        endedEvent.setIntegerValueField(hidTypeField, value: hidNavigationSwipeType)
        endedEvent.setIntegerValueField(swipeMaskField, value: swipeMask)
        endedEvent.setIntegerValueField(phaseField, value: phaseEnded)

        beganEvent.post(tap: .cghidEventTap)
        endedEvent.post(tap: .cghidEventTap)
    }
}

private func sideClickEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }

    let state = Unmanaged<SharedTapState>.fromOpaque(userInfo).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let port = state.getMachPort() {
            CGEvent.tapEnable(tap: port, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    guard type == .otherMouseDown || type == .otherMouseUp else {
        return Unmanaged.passUnretained(event)
    }

    let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)
    guard let button = MouseButton(cgButtonNumber: buttonNumber) else {
        return Unmanaged.passUnretained(event)
    }

    let isDown = (type == .otherMouseDown)
    let decision = state.handleMouseEvent(button: button, isDown: isDown)

    if let callback = decision.captureCallback, let captured = decision.capturedButton {
        callback(captured)
    }

    if let synthetic = decision.syntheticEvent {
        EventSynthesizer.post(synthetic)
    }

    if let telemetry = decision.telemetry {
        state.onTelemetry?(telemetry)
    }

    if decision.shouldConsume {
        return nil
    }
    return Unmanaged.passUnretained(event)
}
