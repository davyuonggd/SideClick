import Foundation
import SideClickCore
import Testing

@Suite("ProfileResolver Tests")
struct ProfileResolverTests {
    @Test("Returns passThrough when master toggle is disabled")
    func masterDisabled() {
        var config = AppConfiguration.makeDefault()
        config.isEnabled = false
        config.forceGlobalOverride = true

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

    @Test("Global override takes precedence over matched profile")
    func globalOverridePrecedence() {
        var config = AppConfiguration.makeDefault()
        config.forceGlobalOverride = true
        config.globalOverrideMapping = SimpleMapping(
            button4Action: .key(keyCode: KeyCodeCatalog.key9, modifiers: [], label: "9"),
            button5Action: .key(keyCode: KeyCodeCatalog.key0, modifiers: [], label: "0")
        )

        let poe2 = FrontmostAppInfo(
            bundleIdentifier: "com.grindinggear.PathOfExile2",
            processName: "PathOfExileClient",
            localizedName: "Path of Exile 2"
        )

        let decision = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: poe2)
        #expect(decision.sourceLabel == "Global Override")
        #expect(decision.action == .key(keyCode: KeyCodeCatalog.key9, modifiers: [], label: "9"))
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
        #expect(m4.action == .browserBack)
        #expect(m5.action == .browserForward)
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
        #expect(downKey == .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .shift, isDown: true))
        #expect(tracker.activeCount == 1)

        let upKey = tracker.mouseUp(buttonNumber: MouseButton.button4.cgButtonNumber)
        #expect(upKey == .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .shift, isDown: false))
        #expect(tracker.activeCount == 0)

        let downBack = tracker.mouseDown(buttonNumber: 3, action: .browserBack)
        #expect(downBack == .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .command, isDown: true))
        let upBack = tracker.mouseUp(buttonNumber: 3)
        #expect(upBack == .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .command, isDown: false))

        let downForward = tracker.mouseDown(buttonNumber: 4, action: .browserForward)
        #expect(downForward == .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: .command, isDown: true))
        let upForward = tracker.mouseUp(buttonNumber: 4)
        #expect(upForward == .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: .command, isDown: false))

        let downMod = tracker.mouseDown(
            buttonNumber: 4,
            action: .modifierKey(keyCode: KeyCodeCatalog.control, modifier: .control, label: "Left Control")
        )
        #expect(downMod == .modifier(keyCode: KeyCodeCatalog.control, modifier: .control, isDown: true))
        let upMod = tracker.mouseUp(buttonNumber: 4)
        #expect(upMod == .modifier(keyCode: KeyCodeCatalog.control, modifier: .control, isDown: false))
    }

    @Test("Pass-through actions are not tracked")
    func passThroughUntracked() {
        var tracker = HoldStateTracker()
        #expect(tracker.mouseDown(buttonNumber: 3, action: .passThrough) == nil)
        #expect(tracker.activeCount == 0)
        #expect(tracker.mouseUp(buttonNumber: 3) == nil)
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
        #expect(downEvent == .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], isDown: true))

        // Confirm Safari would resolve differently now.
        let safariDecision = ProfileResolver.resolve(button: .button4, config: config, frontmostApp: safari)
        #expect(safariDecision.action == .browserBack)

        // Release must still emit '[' with no modifiers so it does not get stuck!
        let upEvent = tracker.mouseUp(buttonNumber: 3)
        #expect(upEvent == .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], isDown: false))
        #expect(tracker.activeCount == 0)
    }

    @Test("releaseAll emits releases for every held button and clears state")
    func releaseAll() {
        var tracker = HoldStateTracker()
        _ = tracker.mouseDown(
            buttonNumber: 4,
            action: .modifierKey(keyCode: KeyCodeCatalog.shift, modifier: .shift, label: "Left Shift")
        )
        _ = tracker.mouseDown(
            buttonNumber: 3,
            action: .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], label: "[")
        )

        let released = tracker.releaseAll()
        #expect(released == [
            .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: [], isDown: false),
            .modifier(keyCode: KeyCodeCatalog.shift, modifier: .shift, isDown: false)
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
        #expect(loaded.forceGlobalOverride == false)
        #expect(loaded.appProfiles.contains(where: { $0.name == "Path of Exile 2" }))
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test("Round-trips configuration through JSON cleanly")
    func roundTrip() throws {
        let url = makeTempConfigURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ConfigStore(fileURL: url)
        var config = AppConfiguration.makeDefault()
        config.forceGlobalOverride = true
        config.appProfiles[0].button4Action = .key(
            keyCode: KeyCodeCatalog.f13,
            modifiers: [.shift, .control],
            label: "F13"
        )
        config.appProfiles[0].button5Action = .modifierKey(
            keyCode: KeyCodeCatalog.control,
            modifier: .control,
            label: "Left Control"
        )

        try store.save(config)
        let reloaded = store.load()

        #expect(reloaded == config)
    }
}
