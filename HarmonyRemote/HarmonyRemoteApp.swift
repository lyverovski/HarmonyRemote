import SwiftUI

@main
struct HarmonyRemoteApp: App {
    @StateObject private var client = HarmonyClient()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(client)
                .onAppear { client.connect() }
                .onChange(of: scenePhase) { phase in
                    switch phase {
                    case .active: client.connect()
                    case .background: client.disconnect()
                    default: break
                    }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var client: HarmonyClient
    @State private var showingHubSetup = false

    var body: some View {
        TabView {
            ActivitiesView()
                .tabItem { Label("Activities", systemImage: "square.grid.2x2") }
            RemoteView()
                .tabItem { Label("Remote", systemImage: "av.remote") }
        }
        .environment(\.showHubSetup, { showingHubSetup = true })
        .sheet(isPresented: $showingHubSetup) { HubSetupView() }
        // First launch: nothing saved yet, so go straight to finding the Hub.
        .onReceive(client.$state) { state in
            if state == .needsHub { showingHubSetup = true }
        }
    }
}

struct ConnectionBanner: View {
    @EnvironmentObject var client: HarmonyClient
    @Environment(\.showHubSetup) private var showHubSetup

    var body: some View {
        switch client.state {
        case .connected:
            EmptyView()
        case .connecting, .disconnected:
            HStack(spacing: 8) {
                ProgressView()
                Text("Connecting to the Hub…").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal)
        case .needsHub:
            HStack {
                Text("No Hub selected").font(.subheadline.weight(.medium))
                Spacer()
                Button("Find Hub") { showHubSetup() }.buttonStyle(.bordered)
            }
            .padding(12)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal)
        case .failed(let message):
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Can't reach the Hub").font(.subheadline.weight(.medium))
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(spacing: 6) {
                    Button("Retry") { client.connect() }.buttonStyle(.bordered)
                    Button("Find Hub") { showHubSetup() }.font(.caption)
                }
            }
            .padding(12)
            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal)
        }
    }
}
