import Foundation

/// App-wide settings. The Hub's address is found by scanning (or entered by hand)
/// and saved on the phone, not set here.
enum HubConfig {
    /// Activity IDs you don't want to see as tiles (for example "44913440" for Play PS4).
    static let hiddenActivityIDs: Set<String> = []
}

/// Device IDs from `aioharmony show_config` on the "Basement" Hub.
enum DeviceID {
    static let receiver = "15651624"   // Yamaha AV Receiver
    static let tv = "15651644"         // Panasonic TV
    static let dvr = "59478934"        // Arris DVR (Bell Fibe box)
}

struct Activity: Identifiable, Hashable {
    let id: String
    let label: String
}

/// What the Remote tab shows for the running activity.
struct RemoteProfile {
    var volumeDevice: String = DeviceID.receiver
    /// Device that receives the D-pad, transport and extra keys. nil = hide them.
    var navDevice: String? = nil
    var okCommand: String = "OK"
    var showChannels = false
    var extras: [Extra] = []
    var hint: String? = nil

    struct Extra: Hashable {
        let title: String
        let command: String
    }

    static func forActivity(label: String?) -> RemoteProfile {
        let l = (label ?? "").lowercased()
        if l.contains("netflix") {
            return RemoteProfile(navDevice: DeviceID.tv, okCommand: "OK",
                                 extras: [Extra(title: "Return", command: "Return"),
                                          Extra(title: "Home", command: "Home"),
                                          Extra(title: "Menu", command: "Menu")])
        }
        if l.contains("tv") {
            return RemoteProfile(navDevice: DeviceID.dvr, okCommand: "Select", showChannels: true,
                                 extras: [Extra(title: "Menu", command: "Menu"),
                                          Extra(title: "Info", command: "Info"),
                                          Extra(title: "Exit", command: "Exit")])
        }
        return RemoteProfile(hint: "Only volume and mute are available for this activity.")
    }
}

enum Symbols {
    static func forLabel(_ label: String) -> String {
        let l = label.lowercased()
        if l.contains("off") { return "power" }
        if l.contains("ps4") || l.contains("game") { return "gamecontroller" }
        if l.contains("netflix") { return "play.tv" }
        if l.contains("dvd") || l.contains("movie") { return "film" }
        if l.contains("cd") || l.contains("music") || l.contains("listen") || l.contains("radio") { return "music.note" }
        if l.contains("tv") { return "tv" }
        return "square.grid.2x2"
    }
}

// MARK: - Activities screen

/// One tile in the Activities section.
enum HomeTile: Hashable {
    case activity(Activity)
    /// An activity that isn't set up on the Hub yet. Shown greyed out.
    case placeholder(title: String, symbol: String)
    case powerOff
}

enum HomeLayout {
    /// Builds the Activities section: the Hub's activities in Hub order, a
    /// "Listen to Music" placeholder until the Hub has a music activity, then Power off.
    static func activityTiles(from activities: [Activity]) -> [HomeTile] {
        var tiles = activities.map(HomeTile.activity)
        if !activities.contains(where: { isMusic($0.label) }) {
            tiles.append(.placeholder(title: "Listen to Music", symbol: "music.note"))
        }
        tiles.append(.powerOff)
        return tiles
    }

    private static func isMusic(_ label: String) -> Bool {
        let l = label.lowercased()
        return l.contains("music") || l.contains("cd") || l.contains("listen")
    }
}

// MARK: - Quick actions

/// A one-tap fix that sends device commands directly, outside of any activity.
struct QuickAction: Identifiable, Hashable {
    enum Kind: Hashable {
        case command(device: String, command: String)
        case menu([Option])
    }

    struct Option: Hashable {
        let title: String
        let device: String
        let command: String
    }

    var id: String { title }
    let title: String
    let symbol: String
    let kind: Kind
}

enum QuickActions {
    /// Only discrete commands: toggles would drift out of sync with the Hub's state.
    static let all: [QuickAction] = [
        QuickAction(title: "Turn on TV", symbol: "tv", kind: .command(device: DeviceID.tv, command: "PowerOn")),
        QuickAction(title: "Turn off TV", symbol: "tv.slash", kind: .command(device: DeviceID.tv, command: "PowerOff")),
        QuickAction(title: "Change TV Input", symbol: "rectangle.on.rectangle", kind: .menu([
            .init(title: "HDMI 1", device: DeviceID.tv, command: "InputHdmi1"),
            .init(title: "HDMI 2", device: DeviceID.tv, command: "InputHdmi2"),
            .init(title: "HDMI 3", device: DeviceID.tv, command: "InputHdmi3"),
            .init(title: "Component", device: DeviceID.tv, command: "InputComponent"),
            .init(title: "Video", device: DeviceID.tv, command: "InputVideo"),
            .init(title: "Antenna / Cable", device: DeviceID.tv, command: "InputAnt/CableIn"),
        ])),
    ]
}
