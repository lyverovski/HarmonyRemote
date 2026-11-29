import Testing
@testable import HarmonyRemote

@Suite("Activities section layout")
struct HomeLayoutTests {
    private let hubActivities = [
        Activity(id: "6627068", label: "Watch Netflix"),
        Activity(id: "44913440", label: "Play PS4"),
        Activity(id: "6626911", label: "Watch a DVD Movie"),
        Activity(id: "6626871", label: "Watch TV"),
    ]

    @Test("should keep the Hub's activity order")
    func keepsHubOrder() {
        let tiles = HomeLayout.activityTiles(from: hubActivities)
        let ids = tiles.compactMap { tile -> String? in
            if case .activity(let a) = tile { return a.id }
            return nil
        }
        #expect(ids == hubActivities.map(\.id))
    }

    @Test("should always end with the Power off tile")
    func endsWithPowerOff() {
        #expect(HomeLayout.activityTiles(from: hubActivities).last == .powerOff)
        #expect(HomeLayout.activityTiles(from: []).last == .powerOff)
    }

    @Test("should show a Listen to Music placeholder just before Power off when the Hub has no music activity")
    func addsMusicPlaceholder() {
        let tiles = HomeLayout.activityTiles(from: hubActivities)
        #expect(tiles.count == hubActivities.count + 2)
        #expect(tiles[tiles.count - 2] == .placeholder(title: "Listen to Music", symbol: "music.note"))
    }

    @Test("should drop the placeholder once the Hub has a music activity", arguments: [
        "Listen to CDs", "Listen to Music", "Play Music",
    ])
    func dropsPlaceholderWhenMusicExists(label: String) {
        let tiles = HomeLayout.activityTiles(from: hubActivities + [Activity(id: "1", label: label)])
        #expect(!tiles.contains { if case .placeholder = $0 { return true }; return false })
    }
}

@Suite("Quick actions")
struct QuickActionsTests {
    @Test("should list Turn on TV, Turn off TV and Change TV Input in that order")
    func order() {
        #expect(QuickActions.all.map(\.title) == ["Turn on TV", "Turn off TV", "Change TV Input"])
    }

    @Test("should use the TV's discrete power commands")
    func discretePower() {
        #expect(QuickActions.all[0].kind == .command(device: DeviceID.tv, command: "PowerOn"))
        #expect(QuickActions.all[1].kind == .command(device: DeviceID.tv, command: "PowerOff"))
    }

    @Test("should offer only TV input commands in the input menu")
    func inputMenu() throws {
        guard case .menu(let options) = QuickActions.all[2].kind else {
            Issue.record("Change TV Input should be a menu")
            return
        }
        #expect(!options.isEmpty)
        for option in options {
            #expect(option.device == DeviceID.tv)
            #expect(option.command.hasPrefix("Input"))
        }
    }

    @Test("should never send a toggle command")
    func noToggles() {
        let commands = QuickActions.all.flatMap { action -> [String] in
            switch action.kind {
            case .command(_, let command): return [command]
            case .menu(let options): return options.map(\.command)
            }
        }
        #expect(!commands.contains { $0.contains("Toggle") })
    }
}
