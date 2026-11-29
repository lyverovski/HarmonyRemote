import SwiftUI

struct RemoteView: View {
    @EnvironmentObject var client: HarmonyClient

    var body: some View {
        NavigationStack {
            Group {
                if let activity = client.currentActivity {
                    remote(for: activity)
                } else {
                    VStack(spacing: 12) {
                        ConnectionBanner()
                        Spacer()
                        Image(systemName: "av.remote").font(.largeTitle).foregroundStyle(.secondary)
                        Text("Start an activity to use the remote.")
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(client.currentActivity?.label ?? "Remote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let activity = client.currentActivity {
                    // Re-sends the activity so every device gets the right power and input again.
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Fix it") { client.start(activity.id) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func remote(for activity: Activity) -> some View {
        let profile = RemoteProfile.forActivity(label: activity.label)
        VStack(spacing: 14) {
            ConnectionBanner()

            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 10) {
                    RemoteKey(symbol: "plus", caption: "Vol", device: profile.volumeDevice, command: "VolumeUp", hold: true)
                    RemoteKey(symbol: "speaker.slash", caption: "Mute", device: profile.volumeDevice, command: "Mute")
                    RemoteKey(symbol: "minus", caption: "Vol", device: profile.volumeDevice, command: "VolumeDown", hold: true)
                }
                if profile.showChannels, let nav = profile.navDevice {
                    VStack(spacing: 10) {
                        RemoteKey(symbol: "chevron.up", caption: "Ch", device: nav, command: "ChannelUp")
                        RemoteKey(symbol: "list.bullet", caption: "Guide", device: nav, command: "Guide")
                        RemoteKey(symbol: "chevron.down", caption: "Ch", device: nav, command: "ChannelDown")
                    }
                }
            }
            .padding(.horizontal)

            if let nav = profile.navDevice {
                dpad(device: nav, ok: profile.okCommand)
                HStack(spacing: 10) {
                    RemoteKey(symbol: "backward.fill", device: nav, command: "Rewind", compact: true)
                    RemoteKey(symbol: "play.fill", device: nav, command: "Play", compact: true)
                    RemoteKey(symbol: "pause.fill", device: nav, command: "Pause", compact: true)
                    RemoteKey(symbol: "forward.fill", device: nav, command: "FastForward", compact: true)
                }
                .padding(.horizontal)
                HStack(spacing: 10) {
                    ForEach(profile.extras, id: \.command) { extra in
                        RemoteKey(title: extra.title, device: nav, command: extra.command, compact: true)
                    }
                }
                .padding(.horizontal)
            }

            if let hint = profile.hint {
                Text(hint).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
    }

    private func dpad(device: String, ok: String) -> some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                Color.clear.frame(height: 1)
                RemoteKey(symbol: "chevron.up", device: device, command: "DirectionUp", compact: true)
                Color.clear.frame(height: 1)
            }
            GridRow {
                RemoteKey(symbol: "chevron.left", device: device, command: "DirectionLeft", compact: true)
                RemoteKey(title: "OK", device: device, command: ok, compact: true, prominent: true)
                RemoteKey(symbol: "chevron.right", device: device, command: "DirectionRight", compact: true)
            }
            GridRow {
                Color.clear.frame(height: 1)
                RemoteKey(symbol: "chevron.down", device: device, command: "DirectionDown", compact: true)
                Color.clear.frame(height: 1)
            }
        }
        .padding(.horizontal)
    }
}

/// One remote button. `hold` keys send "press" on touch-down and "release" on
/// touch-up, so holding volume keeps the Hub repeating the IR signal.
struct RemoteKey: View {
    @EnvironmentObject var client: HarmonyClient

    var symbol: String? = nil
    var title: String? = nil
    var caption: String? = nil
    let device: String
    let command: String
    var hold = false
    var compact = false
    var prominent = false

    @State private var down = false

    var body: some View {
        VStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.title3) }
            if let title { Text(title).font(.body.weight(.medium)) }
            if let caption { Text(caption).font(.caption) }
        }
        .foregroundStyle(prominent ? Color.accentColor : Color.primary)
        .frame(maxWidth: .infinity, minHeight: compact ? 52 : 84)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(prominent ? Color.accentColor.opacity(0.15) : Color(.secondarySystemGroupedBackground))
        )
        .opacity(down ? 0.6 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !down else { return }
                    down = true
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if hold { client.press(device: device, command: command) }
                }
                .onEnded { _ in
                    down = false
                    if hold {
                        client.release(device: device, command: command)
                    } else {
                        client.tap(device: device, command: command)
                    }
                }
        )
        .onDisappear {
            if down && hold { client.release(device: device, command: command) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title ?? caption ?? command)
        .accessibilityAddTraits(.isButton)
    }
}
