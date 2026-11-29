import SwiftUI

struct ActivitiesView: View {
    @EnvironmentObject var client: HarmonyClient
    @Environment(\.showHubSetup) private var showHubSetup
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ConnectionBanner()

                    SectionHeader("Activities")
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(HomeLayout.activityTiles(from: client.activities), id: \.self) { tile in
                            activityTile(tile)
                        }
                    }
                    .padding(.horizontal)

                    SectionHeader("Quick Actions").padding(.top, 12)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(QuickActions.all) { action in
                            quickActionTile(action)
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical, 8)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Basement")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showHubSetup() } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Hub settings")
                }
            }
        }
    }

    @ViewBuilder
    private func activityTile(_ tile: HomeTile) -> some View {
        switch tile {
        case .activity(let activity):
            TileButton(
                title: activity.label,
                symbol: Symbols.forLabel(activity.label),
                status: status(for: activity.id, running: client.currentActivityID == activity.id),
                highlighted: client.currentActivityID == activity.id
            ) { client.start(activity.id) }
        case .placeholder(let title, let symbol):
            TileLabel(title: title, symbol: symbol, status: .note("Not set up"), highlighted: false)
                .opacity(0.45)
        case .powerOff:
            TileButton(title: "Power off", symbol: "power",
                       status: status(for: "-1", running: false), highlighted: false) {
                client.start("-1")
            }
        }
    }

    @ViewBuilder
    private func quickActionTile(_ action: QuickAction) -> some View {
        switch action.kind {
        case .command(let device, let command):
            TileButton(title: action.title, symbol: action.symbol, status: .none, highlighted: false) {
                client.tap(device: device, command: command)
            }
        case .menu(let options):
            Menu {
                ForEach(options, id: \.self) { option in
                    Button(option.title) {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        client.tap(device: option.device, command: option.command)
                    }
                }
            } label: {
                TileLabel(title: action.title, symbol: action.symbol, status: .none, highlighted: false)
            }
        }
    }

    private func status(for id: String, running: Bool) -> TileStatus {
        if client.startingActivityID == id { return .starting }
        return running ? .note("Running") : .none
    }
}

private struct SectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.title3.weight(.semibold))
            .padding(.horizontal)
    }
}

enum TileStatus: Equatable {
    case none, starting
    case note(String)
}

/// A tappable tile with haptic feedback.
struct TileButton: View {
    let title: String
    let symbol: String
    let status: TileStatus
    let highlighted: Bool
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
        } label: {
            TileLabel(title: title, symbol: symbol, status: status, highlighted: highlighted)
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// The tile's look: icon top-left, name and status bottom-left. A highlighted
/// tile (the running activity) gets an accent fill and a 2 pt accent border.
struct TileLabel: View {
    let title: String
    let symbol: String
    let status: TileStatus
    let highlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.title2)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                switch status {
                case .none:
                    EmptyView()
                case .starting:
                    HStack(spacing: 4) {
                        ProgressView().controlSize(.mini)
                        Text("Starting…").font(.caption2)
                    }
                case .note(let text):
                    Text(text).font(.caption2)
                }
            }
        }
        .foregroundStyle(highlighted ? Color.accentColor : Color.primary)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(highlighted ? Color.accentColor.opacity(0.15) : Color(.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.accentColor, lineWidth: highlighted ? 2 : 0)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
