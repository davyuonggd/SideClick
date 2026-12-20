import CoreGraphics
import Foundation
import SideClickCore
import Testing

@Suite("ProfileResolver Tests")
struct ProfileResolverTests {
    @Test("Returns passThrough when master toggle is disabled")
    func masterDisabled() {
        var config = AppConfiguration.makeDefault()
        config.isEnabled = false

        let app = FrontmostAppInfo(
            bundleIdentifier: "com.grindinggear.PathOfExile2",
            processName: "PathOfExileClient",
            localizedName: "Path of Exile 2"
        )

        let m4 = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: app)
        let m5 = ProfileResolver.resolve(button: .button5, config: config, frontmostApp: app)

        #expect(m4.action == .passThrough)
        #expect(m4.sourceLabel == "Paused")
        #expect(m5.action == .passThrough)
    }

    @Test("Matches native Path of Exile 2 profile across common names and bundle IDs")
    func matchesPathOfExile2() {
        let config = AppConfiguration.makeDefault()
        let variants = [
            FrontmostAppInfo(bundleIdentifier: nil, processName: "PathOfExile2", localizedName: "Path of Exile 2"),
            FrontmostAppInfo(bundleIdentifier: "com.example.unknown", processName: "PathOfExileClient", localizedName: "Client"),
            FrontmostAppInfo(bundleIdentifier: "com.grindinggear.PathOfExile2", processName: "Game", localizedName: "Game"),
            FrontmostAppInfo(bundleIdentifier: "com.valve.steam.app.poe2", processName: "app", localizedName: "app")
        ]

        for app in variants {
            let m4 = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: app)
            let m5 = ProfileResolver.resolve(button: .button5, config: config, frontmostApp: app)
            #expect(m4.sourceLabel == "Path of Exile 2")
            #expect(m4.action == .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], label: "["))
            #expect(m5.action == .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: [], label: "]"))
        }
    }

    @Test("Matches explicit bundle ID case-insensitively")
    func matchesBundleIDCaseInsensitive() {
        var config = AppConfiguration.makeDefault()
        config.appProfiles.append(
            AppProfile(
                name: "Custom Game",
                matchBundleID: "Com.Example.MyGame",
                matchProcessKeywords: [],
                isEnabled: true,
                button4Action: .key(keyCode: KeyCodeCatalog.f13, modifiers: [], label: "F13"),
                button5Action: .key(keyCode: KeyCodeCatalog.f14, modifiers: [], label: "F14")
            )
        )

        let app = FrontmostAppInfo(
            bundleIdentifier: "com.example.mygame",
            processName: "RandomName",
            localizedName: "RandomName"
        )
        let decision = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: app)
        #expect(decision.sourceLabel == "Custom Game")
        #expect(decision.action == .key(keyCode: KeyCodeCatalog.f13, modifiers: [], label: "F13"))
    }

    @Test("Skips disabled profiles and falls back to default mapping")
    func disabledProfileFallback() {
        var config = AppConfiguration.makeDefault()
        config.appProfiles[0].isEnabled = false

        let poe2 = FrontmostAppInfo(
            bundleIdentifier: "com.grindinggear.PathOfExile2",
            processName: "PathOfExileClient",
            localizedName: "Path of Exile 2"
        )
        let m4 = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: poe2)
        let m5 = ProfileResolver.resolve(button: .button5, config: config, frontmostApp: poe2)
        #expect(m4.sourceLabel == "Default")
        #expect(m4.action == .universalBack)
        #expect(m5.action == .universalForward)
    }

    @Test("Resolves Middle Click and arbitrary extra buttons with passThrough fallback")
    func multiButtonResolution() {
        var config = AppConfiguration.makeDefault()
        config.defaultMapping.setAction(.key(keyCode: KeyCodeCatalog.f13, modifiers: [], label: "F13"), for: .middle)
        config.appProfiles[0].setAction(.key(keyCode: KeyCodeCatalog.key9, modifiers: [], label: "9"), for: .button6)
        config.appProfiles[0].setAction(.key(keyCode: KeyCodeCatalog.key0, modifiers: [], label: "0"), for: .button12)

        let poe2 = FrontmostAppInfo(
            bundleIdentifier: "com.grindinggear.PathOfExile2",
            processName: "PathOfExile2",
            localizedName: "Path of Exile 2"
        )
        let safari = FrontmostAppInfo(
            bundleIdentifier: "com.apple.Safari",
            processName: "Safari",
            localizedName: "Safari"
        )

        #expect(ProfileResolver.resolve(button: .middle, config: config, frontmostApp: safari).action == .key(keyCode: KeyCodeCatalog.f13, modifiers: [], label: "F13"))
        #expect(ProfileResolver.resolve(button: .button6, config: config, frontmostApp: safari).action == .passThrough)
        #expect(ProfileResolver.resolve(button: .button6, config: config, frontmostApp: poe2).action == .key(keyCode: KeyCodeCatalog.key9, modifiers: [], label: "9"))
        #expect(ProfileResolver.resolve(button: .button12, config: config, frontmostApp: poe2).action == .key(keyCode: KeyCodeCatalog.key0, modifiers: [], label: "0"))
        #expect(ProfileResolver.resolve(button: .button7, config: config, frontmostApp: poe2).action == .passThrough)

        let poe2Mapped = ProfileResolver.activeMappedButtons(config: config, frontmostApp: poe2)
        #expect(poe2Mapped == [.button4, .button5, .button6, .button12])
    }
}

@Suite("MouseButton Tests")
struct MouseButtonTests {
    @Test("Enforces valid range M3–M32 and protects M1/M2")
    func boundsAndNames() {
        #expect(MouseButton(cgButtonNumber: 0) == nil)
        #expect(MouseButton(cgButtonNumber: 1) == nil)
        #expect(MouseButton(cgButtonNumber: 32) == nil)
        #expect(MouseButton(displayNumber: 1) == nil)
        #expect(MouseButton(displayNumber: 2) == nil)
        #expect(MouseButton(displayNumber: 33) == nil)

        #expect(MouseButton(cgButtonNumber: 2) == .middle)
        #expect(MouseButton(displayNumber: 3)?.displayName == "Middle Click (M3)")
        #expect(MouseButton.middle.shortName == "M3")
        #expect(MouseButton.button4.displayName == "Mouse 4 (Back)")
        #expect(MouseButton.button4.shortName == "M4")
        #expect(MouseButton.button5.displayName == "Mouse 5 (Forward)")
        #expect(MouseButton.button5.shortName == "M5")
        #expect(MouseButton(displayNumber: 6)?.displayName == "Mouse 6 (M6)")
        #expect(MouseButton(displayNumber: 12)?.shortName == "M12")
        #expect(MouseButton(cgButtonNumber: 31)?.displayNumber == 32)
        #expect(MouseButton.middle < MouseButton.button4)
        #expect(MouseButton.button5 < MouseButton.button12)
    }
}

@Suite("HoldStateTracker Tests")
struct HoldStateTrackerTests {
    @Test("Normal down and up emits matching synthetic events")
    func normalLifecycle() {
        var tracker = HoldStateTracker()

        let downKey = tracker.mouseDown(
            buttonNumber: MouseButton.button4.cgButtonNumber,
            action: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .shift, label: "[")
        )
        #expect(downKey == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .shift, isDown: true)))
        #expect(tracker.activeCount == 1)

        let upKey = tracker.mouseUp(buttonNumber: MouseButton.button4.cgButtonNumber)
        #expect(upKey == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .shift, isDown: false)))
        #expect(tracker.activeCount == 0)

        let downBack = tracker.mouseDown(buttonNumber: 3, action: .browserBack)
        #expect(downBack == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .command, isDown: true)))
        let upBack = tracker.mouseUp(buttonNumber: 3)
        #expect(upBack == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .command, isDown: false)))

        let downForward = tracker.mouseDown(buttonNumber: 4, action: .browserForward)
        #expect(downForward == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: .command, isDown: true)))
        let upForward = tracker.mouseUp(buttonNumber: 4)
        #expect(upForward == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: .command, isDown: false)))

        let downMod = tracker.mouseDown(
            buttonNumber: 4,
            action: .modifierKey(keyCode: KeyCodeCatalog.control, modifier: .control, label: "Left Control")
        )
        #expect(downMod == HoldTransition(shouldConsume: true, syntheticEvent: .modifier(keyCode: KeyCodeCatalog.control, modifier: .control, isDown: true)))
        let upMod = tracker.mouseUp(buttonNumber: 4)
        #expect(upMod == HoldTransition(shouldConsume: true, syntheticEvent: .modifier(keyCode: KeyCodeCatalog.control, modifier: .control, isDown: false)))
    }

    @Test("Universal swipe actions emit discrete swipe on down and consume up cleanly")
    func universalSwipeLifecycle() {
        var tracker = HoldStateTracker()

        let downBack = tracker.mouseDown(buttonNumber: 3, action: .universalBack)
        #expect(downBack == HoldTransition(shouldConsume: true, syntheticEvent: .navigationSwipe(.back)))
        #expect(tracker.activeCount == 1)

        let upBack = tracker.mouseUp(buttonNumber: 3)
        #expect(upBack == HoldTransition(shouldConsume: true, syntheticEvent: nil))
        #expect(tracker.activeCount == 0)

        let downForward = tracker.mouseDown(buttonNumber: 5, action: .universalForward)
        #expect(downForward == HoldTransition(shouldConsume: true, syntheticEvent: .navigationSwipe(.forward)))
        #expect(tracker.releaseAll().isEmpty)
        #expect(tracker.activeCount == 0)
    }

    @Test("System actions emit discrete event on down, consume up, and emit nothing on releaseAll")
    func systemActionLifecycle() {
        var tracker = HoldStateTracker()

        let downMC = tracker.mouseDown(buttonNumber: 2, action: .missionControl)
        #expect(downMC == HoldTransition(shouldConsume: true, syntheticEvent: .systemAction(.missionControl)))
        #expect(tracker.activeCount == 1)
        #expect(tracker.mouseUp(buttonNumber: 2) == HoldTransition(shouldConsume: true, syntheticEvent: nil))
        #expect(tracker.activeCount == 0)

        let downExpose = tracker.mouseDown(buttonNumber: 3, action: .appExpose)
        #expect(downExpose == HoldTransition(shouldConsume: true, syntheticEvent: .systemAction(.appExpose)))
        let downDesktop = tracker.mouseDown(buttonNumber: 4, action: .showDesktop)
        #expect(downDesktop == HoldTransition(shouldConsume: true, syntheticEvent: .systemAction(.showDesktop)))
        #expect(tracker.activeCount == 2)
        #expect(tracker.releaseAll().isEmpty)
        #expect(tracker.activeCount == 0)
    }

    @Test("Pass-through actions are not tracked")
    func passThroughUntracked() {
        var tracker = HoldStateTracker()
        #expect(tracker.mouseDown(buttonNumber: 3, action: .passThrough) == HoldTransition(shouldConsume: false, syntheticEvent: nil))
        #expect(tracker.activeCount == 0)
        #expect(tracker.mouseUp(buttonNumber: 3) == HoldTransition(shouldConsume: false, syntheticEvent: nil))
    }

    @Test("Releases the originally pressed key even if profile changes mid-hold")
    func midHoldProfileSwitch() {
        var tracker = HoldStateTracker()
        let config = AppConfiguration.makeDefault()

        let poe2 = FrontmostAppInfo(
            bundleIdentifier: "com.grindinggear.PathOfExile2",
            processName: "PathOfExile2",
            localizedName: "Path of Exile 2"
        )
        let safari = FrontmostAppInfo(
            bundleIdentifier: "com.apple.Safari",
            processName: "Safari",
            localizedName: "Safari"
        )

        let pressDecision = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: poe2)
        let downEvent = tracker.mouseDown(buttonNumber: 3, action: pressDecision.action)
        #expect(downEvent == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], isDown: true)))

        // Confirm Safari would resolve differently now.
        let safariDecision = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: safari)
        #expect(safariDecision.action == .universalBack)

        // Release must still emit '[' with no modifiers so it does not get stuck!
        let upEvent = tracker.mouseUp(buttonNumber: 3)
        #expect(upEvent == HoldTransition(shouldConsume: true, syntheticEvent: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], isDown: false)))
        #expect(tracker.activeCount == 0)
    }

    @Test("releaseAll emits releases for every held key button across M3–M12 and clears state")
    func releaseAll() {
        var tracker = HoldStateTracker()
        _ = tracker.mouseDown(
            buttonNumber: MouseButton.middle.cgButtonNumber,
            action: .universalBack
        )
        _ = tracker.mouseDown(
            buttonNumber: 4,
            action: .modifierKey(keyCode: KeyCodeCatalog.shift, modifier: .shift, label: "Left Shift")
        )
        _ = tracker.mouseDown(
            buttonNumber: 3,
            action: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], label: "[")
        )
        _ = tracker.mouseDown(
            buttonNumber: MouseButton.button12.cgButtonNumber,
            action: .key(keyCode: KeyCodeCatalog.f13, modifiers: [], label: "F13")
        )

        let released = tracker.releaseAll()
        #expect(released == [
            .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], isDown: false),
            .modifier(keyCode: KeyCodeCatalog.shift, modifier: .shift, isDown: false),
            .key(keyCode: KeyCodeCatalog.f13, modifiers: [], isDown: false)
        ])
        #expect(tracker.activeCount == 0)
        #expect(tracker.releaseAll().isEmpty)
    }
}

@Suite("KeyCodeCatalog Tests")
struct KeyCodeCatalogTests {
    @Test("Provides expected labels for common gaming and modifier keys")
    func expectedLabels() {
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.leftBracket) == "[")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.rightBracket) == "]")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.key9) == "9")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.key0) == "0")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.f13) == "F13")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.control) == "Left Control")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.shift) == "Left Shift")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.missionControl) == "Mission Control")
        #expect(KeyCodeCatalog.label(for: KeyCodeCatalog.launchpad) == "Launchpad")
    }

    @Test("Maps recorded key codes to native system actions, modifiers, or key shortcuts")
    func recordedActionMapping() {
        #expect(KeyCodeCatalog.recordedAction(forKeyCode: KeyCodeCatalog.missionControl, modifiers: []) == .missionControl)
        #expect(
            KeyCodeCatalog.recordedAction(
                forKeyCode: KeyCodeCatalog.upArrow,
                modifiers: .control,
                matchedSystemAction: .missionControl
            ) == .missionControl
        )
        #expect(
            KeyCodeCatalog.recordedAction(
                forKeyCode: KeyCodeCatalog.upArrow,
                modifiers: .control,
                matchedSystemAction: nil
            ) == .key(keyCode: KeyCodeCatalog.upArrow, modifiers: .control, label: "Up Arrow")
        )
        #expect(
            KeyCodeCatalog.recordedAction(forKeyCode: KeyCodeCatalog.control, modifiers: []) ==
            .modifierKey(keyCode: KeyCodeCatalog.control, modifier: .control, label: "Left Control")
        )
    }

    @Test("Returns expected hardware event flags for arrow, function, special, and regular keys")
    func hardwareFlags() {
        #expect(KeyCodeCatalog.hardwareEventFlags(for: KeyCodeCatalog.upArrow) == [.maskNumericPad, .maskSecondaryFn])
        #expect(KeyCodeCatalog.hardwareEventFlags(for: KeyCodeCatalog.downArrow) == [.maskNumericPad, .maskSecondaryFn])
        #expect(KeyCodeCatalog.hardwareEventFlags(for: KeyCodeCatalog.f11) == [.maskSecondaryFn])
        #expect(KeyCodeCatalog.hardwareEventFlags(for: KeyCodeCatalog.f13) == [.maskSecondaryFn])
        #expect(KeyCodeCatalog.hardwareEventFlags(for: KeyCodeCatalog.missionControl) == [.maskSecondaryFn])
        #expect(KeyCodeCatalog.hardwareEventFlags(for: KeyCodeCatalog.launchpad) == [.maskSecondaryFn])
        #expect(KeyCodeCatalog.hardwareEventFlags(for: KeyCodeCatalog.leftBracket).isEmpty)
    }

    @Test("Identifies modifier key codes accurately")
    func modifierDetection() {
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.control) == .control)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.rightControl) == .control)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.shift) == .shift)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.rightShift) == .shift)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.option) == .option)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.rightOption) == .option)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.command) == .command)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.rightCommand) == .command)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.leftBracket) == nil)
        #expect(KeyCodeCatalog.modifierFlag(for: KeyCodeCatalog.f13) == nil)
    }
}

@Suite("ConfigStore Tests")
struct ConfigStoreTests {
    private func makeTempConfigURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("SideClickTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    @Test("Creates default config containing Path of Exile 2 profile when missing")
    func createsDefaultWhenMissing() {
        let url = makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ConfigStore(fileURL: url)
        let loaded = store.load()

        #expect(loaded.isEnabled == true)
        #expect(loaded.appProfiles.contains(where: { $0.name == "Path of Exile 2" }))
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test("Round-trips multi-button configuration and universal swipes through JSON cleanly")
    func roundTrip() throws {
        let url = makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ConfigStore(fileURL: url)
        var config = AppConfiguration.makeDefault()
        config.defaultMapping.setAction(.universalBack, for: .button4)
        config.defaultMapping.setAction(.universalForward, for: .button5)
        config.defaultMapping.setAction(.key(keyCode: KeyCodeCatalog.key9, modifiers: [], label: "9"), for: .middle)
        config.defaultMapping.setAction(.missionControl, for: .button6)
        config.defaultMapping.setAction(.appExpose, for: .button7)
        config.defaultMapping.setAction(.showDesktop, for: .button8)
        config.appProfiles[0].setAction(
            .key(
                keyCode: KeyCodeCatalog.f13,
                modifiers: [.shift, .control],
                label: "F13"
            ),
            for: .button4
        )
        config.appProfiles[0].setAction(
            .modifierKey(
                keyCode: KeyCodeCatalog.control,
                modifier: .control,
                label: "Left Control"
            ),
            for: .button5
        )
        config.appProfiles[0].setAction(
            .key(keyCode: KeyCodeCatalog.key0, modifiers: [], label: "0"),
            for: .button6
        )
        config.appProfiles[0].setAction(
            .key(keyCode: KeyCodeCatalog.f14, modifiers: [], label: "F14"),
            for: .button12
        )

        try store.save(config)
        let reloaded = store.load()

        #expect(reloaded == config)
    }

    @Test("Migrates legacy v1 config: upgrades Default ⌘[/⌘] to Universal Swipe while preserving PoE 2")
    func migratesLegacyV1Config() throws {
        let url = makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let legacyJSON = """
        {
          "appProfiles": [
            {
              "button4Action": { "key": { "keyCode": 33, "label": "[", "modifiers": 0 } },
              "button5Action": { "key": { "keyCode": 30, "label": "]", "modifiers": 0 } },
              "id": "11111111-1111-1111-1111-111111111111",
              "isEnabled": true,
              "matchBundleID": "",
              "matchProcessKeywords": ["path of exile", "pathofexile", "poe2"],
              "name": "Path of Exile 2"
            }
          ],
          "defaultMapping": {
            "button4Action": { "browserBack": {} },
            "button5Action": { "browserForward": {} }
          },
          "forceGlobalOverride": false,
          "globalOverrideMapping": {
            "button4Action": { "key": { "keyCode": 33, "label": "[", "modifiers": 0 } },
            "button5Action": { "key": { "keyCode": 30, "label": "]", "modifiers": 0 } }
          },
          "isEnabled": true
        }
        """

        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(legacyJSON.utf8).write(to: url)

        let store = ConfigStore(fileURL: url)
        let migrated = store.load()

        #expect(migrated.schemaVersion == AppConfiguration.currentSchemaVersion)
        #expect(migrated.defaultMapping.action(for: .button4) == .universalBack)
        #expect(migrated.defaultMapping.action(for: .button5) == .universalForward)
        #expect(migrated.appProfiles[0].action(for: .button4) == .key(keyCode: 33, modifiers: [], label: "["))
        #expect(migrated.appProfiles[0].action(for: .button5) == .key(keyCode: 30, modifiers: [], label: "]"))

        // Verify persisted file is upgraded to v2 so future manual switches back to browserBack stay respected
        let savedData = try Data(contentsOf: url)
        let savedJSON = try #require(JSONSerialization.jsonObject(with: savedData) as? [String: Any])
        #expect(savedJSON["schemaVersion"] as? Int == 2)

        var userSwitchedBack = migrated
        userSwitchedBack.defaultMapping.setAction(.browserBack, for: .button4)
        try store.save(userSwitchedBack)

        let reloadedAfterUserChange = store.load()
        #expect(reloadedAfterUserChange.defaultMapping.action(for: .button4) == .browserBack)
    }
}

@Suite("HIDDeviceDeduplicator Tests")
struct HIDDeviceDeduplicatorTests {
    @Test("Deduplicates Pulsar primary mouse and vendor-defined interfaces into one device")
    func deduplicatesVendorSubInterface() {
        let interfaces = [
            RawHIDMouseInterface(
                vendorID: 0x3710,
                productID: 0x5406,
                locationID: 0x1140000,
                name: "Pulsar 8K Dongle",
                primaryUsagePage: 65285,
                primaryUsage: 0,
                buttonCount: 8,
                fallbackIndex: 0
            ),
            RawHIDMouseInterface(
                vendorID: 0x3710,
                productID: 0x5406,
                locationID: 0x1140000,
                name: "Pulsar 8K Dongle",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 5,
                fallbackIndex: 1
            )
        ]

        let devices = HIDDeviceDeduplicator.deduplicate(interfaces)
        #expect(devices.count == 1)
        #expect(devices[0].name == "Pulsar 8K Dongle")
        #expect(devices[0].buttonCount == 5)
        #expect(devices[0].id == "\(0x3710)-\(0x5406)-\(0x1140000)")
    }

    @Test("Keeps distinct physical devices separate and sorted alphabetically")
    func keepsDistinctDevicesSeparate() {
        let interfaces = [
            RawHIDMouseInterface(
                vendorID: 0x3710,
                productID: 0x5406,
                locationID: 0x1140000,
                name: "Pulsar 8K Dongle",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 5
            ),
            RawHIDMouseInterface(
                vendorID: 0x19f5,
                productID: 0x2620,
                locationID: 0x1130000,
                name: "Air75 V3 Dongle",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 8
            ),
            RawHIDMouseInterface(
                vendorID: 0x303a,
                productID: 0x8298,
                locationID: 0x1110000,
                name: "Creator Micro 2",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 8
            )
        ]

        let devices = HIDDeviceDeduplicator.deduplicate(interfaces)
        #expect(devices.map(\.name) == ["Air75 V3 Dongle", "Creator Micro 2", "Pulsar 8K Dongle"])
    }

    @Test("Uses max button count when one device exposes multiple primary mouse interfaces")
    func maxButtonCountAcrossPrimaryCollections() {
        let interfaces = [
            RawHIDMouseInterface(
                vendorID: 0x046d,
                productID: 0xc092,
                locationID: 0x1200000,
                name: "Gaming Mouse",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 5
            ),
            RawHIDMouseInterface(
                vendorID: 0x046d,
                productID: 0xc092,
                locationID: 0x1200000,
                name: "Gaming Mouse",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 12
            )
        ]

        let devices = HIDDeviceDeduplicator.deduplicate(interfaces)
        #expect(devices.count == 1)
        #expect(devices[0].buttonCount == 12)
    }

    @Test("Scopes button count to selected device and resolves saved selection across port moves")
    func scopingAndSavedSelectionResolution() {
        let keyboard = DetectedMouseDevice(
            id: "\(0x19f5)-\(0x2620)-\(0x1130000)",
            name: "Air75 V3 Dongle",
            buttonCount: 8,
            vendorID: 0x19f5,
            productID: 0x2620,
            locationID: 0x1130000
        )
        let pulsarMovedPort = DetectedMouseDevice(
            id: "\(0x3710)-\(0x5406)-\(0x2250000)",
            name: "Pulsar 8K Dongle",
            buttonCount: 5,
            vendorID: 0x3710,
            productID: 0x5406,
            locationID: 0x2250000
        )
        let devices = [keyboard, pulsarMovedPort]

        // Exact match returns same ID
        #expect(
            HIDDeviceDeduplicator.resolveSavedSelection(savedDeviceID: keyboard.id, devices: devices) == keyboard.id
        )

        // Moved USB port falls back to unique vendor-product match
        let oldPulsarID = "\(0x3710)-\(0x5406)-\(0x1140000)"
        #expect(
            HIDDeviceDeduplicator.resolveSavedSelection(savedDeviceID: oldPulsarID, devices: devices) == pulsarMovedPort.id
        )

        // Unplugged device resolves to nil without losing preference
        let missingID = "\(0x1234)-\(0x5678)-\(0x1110000)"
        #expect(
            HIDDeviceDeduplicator.resolveSavedSelection(savedDeviceID: missingID, devices: devices) == nil
        )

        // Selecting Pulsar scopes grid to 5 buttons even with 8-button keyboard connected
        #expect(
            HIDDeviceDeduplicator.scopedButtonCount(
                devices: devices,
                selectedDeviceID: pulsarMovedPort.id,
                highestObservedForScope: 0
            ) == 5
        )
        #expect(
            HIDDeviceDeduplicator.scopedButtonCount(
                devices: devices,
                selectedDeviceID: nil,
                highestObservedForScope: 0
            ) == 8
        )
    }

    @Test("Filters out keyboard and macro pad virtual mouse interfaces while keeping USB and Bluetooth mice")
    func filtersKeyboardVirtualMice() {
        let interfaces = [
            // Keyboard with Mouse Keys on secondary interface 2
            RawHIDMouseInterface(
                vendorID: 0x19f5,
                productID: 0x2620,
                locationID: 0x1130000,
                name: "Air75 V3 Dongle",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 8,
                usbInterfaceNumber: 2,
                usbInterface0IsKeyboard: true
            ),
            // Macro pad with Mouse Keys on secondary interface 3
            RawHIDMouseInterface(
                vendorID: 0x303a,
                productID: 0x8298,
                locationID: 0x1110000,
                name: "Creator Micro 2",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 8,
                usbInterfaceNumber: 3,
                usbInterface0IsKeyboard: true
            ),
            // Real USB gaming mouse (primary mouse on interface 0)
            RawHIDMouseInterface(
                vendorID: 0x3710,
                productID: 0x5406,
                locationID: 0x1140000,
                name: "Pulsar 8K Dongle",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 5,
                usbInterfaceNumber: 0,
                usbInterface0IsKeyboard: false
            ),
            // Vendor-defined telemetry interface of the same Pulsar dongle
            RawHIDMouseInterface(
                vendorID: 0x3710,
                productID: 0x5406,
                locationID: 0x1140000,
                name: "Pulsar 8K Dongle",
                primaryUsagePage: 65285,
                primaryUsage: 0,
                buttonCount: 8,
                usbInterfaceNumber: 1,
                usbInterface0IsKeyboard: false
            ),
            // Bluetooth mouse (no USB interface number)
            RawHIDMouseInterface(
                vendorID: 0x046d,
                productID: 0xb034,
                locationID: 0x0,
                name: "MX Master 3S",
                primaryUsagePage: 1,
                primaryUsage: 2,
                buttonCount: 7,
                usbInterfaceNumber: nil,
                usbInterface0IsKeyboard: false
            )
        ]

        let devices = HIDDeviceDeduplicator.deduplicate(interfaces)
        #expect(devices.map(\.name) == ["MX Master 3S", "Pulsar 8K Dongle"])
        #expect(devices.map(\.buttonCount) == [7, 5])
    }
}

@Suite("SymbolicHotkeyMatcher Tests")
struct SymbolicHotkeyMatcherTests {
    @Test("Matches custom Mission Control, App Exposé, and Show Desktop bindings with high-bit flags")
    func matchesCustomBindings() {
        let dict: [String: Any] = [
            "32": [
                "enabled": true,
                "value": [
                    "type": "standard",
                    "parameters": [65535, Int(KeyCodeCatalog.upArrow), 8650752] // 0x840000 = Fn + Control
                ]
            ],
            "33": [
                "enabled": true,
                "value": [
                    "type": "standard",
                    "parameters": [65535, Int(KeyCodeCatalog.downArrow), 0x000C0000] // Control + Option
                ]
            ],
            "36": [
                "enabled": true,
                "value": [
                    "type": "standard",
                    "parameters": [65535, Int(KeyCodeCatalog.f11), 0x00100000] // Command
                ]
            ]
        ]

        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.upArrow,
                modifiers: .control,
                symbolicHotKeys: dict
            ) == .missionControl
        )
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.downArrow,
                modifiers: [.control, .option],
                symbolicHotKeys: dict
            ) == .appExpose
        )
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.f11,
                modifiers: .command,
                symbolicHotKeys: dict
            ) == .showDesktop
        )
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.f11,
                modifiers: [],
                symbolicHotKeys: dict
            ) == nil
        )
    }

    @Test("Respects explicitly disabled symbolic hotkeys")
    func respectsDisabledEntries() {
        let dict: [String: Any] = [
            "32": ["enabled": false],
            "33": [
                "enabled": false,
                "value": [
                    "type": "standard",
                    "parameters": [65535, Int(KeyCodeCatalog.downArrow), 0x00040000]
                ]
            ]
        ]

        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.upArrow,
                modifiers: .control,
                symbolicHotKeys: dict
            ) == nil
        )
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.downArrow,
                modifiers: .control,
                symbolicHotKeys: dict
            ) == nil
        )
    }

    @Test("Falls back to macOS defaults when dictionary is present and IDs are omitted")
    func fallsBackToDefaultsWhenOmitted() {
        let dict: [String: Any] = [:]
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.upArrow,
                modifiers: .control,
                symbolicHotKeys: dict
            ) == .missionControl
        )
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.downArrow,
                modifiers: .control,
                symbolicHotKeys: dict
            ) == .appExpose
        )
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.f11,
                modifiers: [],
                symbolicHotKeys: dict
            ) == .showDesktop
        )
    }

    @Test("Returns nil when symbolic hotkeys dictionary is unavailable")
    func nilDictionaryReturnsNil() {
        #expect(
            SymbolicHotkeyMatcher.matchSystemAction(
                keyCode: KeyCodeCatalog.upArrow,
                modifiers: .control,
                symbolicHotKeys: nil
            ) == nil
        )
    }
}
