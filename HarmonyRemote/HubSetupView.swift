import SwiftUI

/// Lets any view open the Hub setup sheet.
private struct ShowHubSetupKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var showHubSetup: () -> Void {
        get { self[ShowHubSetupKey.self] }
        set { self[ShowHubSetupKey.self] = newValue }
    }
}

/// Finds the Hub on the local network, or takes its IP address by hand.
struct HubSetupView: View {
    @EnvironmentObject var client: HarmonyClient
    @Environment(\.dismiss) private var dismiss

    @State private var scanning = false
    @State private var found: [FoundHub] = []
    @State private var scannedOnce = false
    @State private var manualIP = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Current Hub") {
                    Text(client.host ?? "None selected")
                        .foregroundStyle(client.host == nil ? .secondary : .primary)
                }

                Section {
                    if scanning {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Scanning your Wi-Fi network…").foregroundStyle(.secondary)
                        }
                    } else if found.isEmpty && scannedOnce {
                        Text("No Hub found.").foregroundStyle(.secondary)
                    }
                    ForEach(found) { hub in
                        Button { choose(hub.host) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Harmony Hub").foregroundStyle(.primary)
                                    Text(hub.host).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if hub.host == client.host {
                                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                    }
                    Button("Scan again") { Task { await scan() } }
                        .disabled(scanning)
                } header: {
                    Text("On this network")
                } footer: {
                    if found.isEmpty && scannedOnce && !scanning {
                        Text("Make sure the phone is on the same Wi-Fi as the Hub, and that Local Network access is on in Settings > Privacy & Security > Local Network.")
                    }
                }

                Section {
                    TextField("192.168.1.20", text: $manualIP)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Connect") { choose(manualIP.trimmingCharacters(in: .whitespaces)) }
                        .disabled(!HubScanner.isValidIPv4(manualIP.trimmingCharacters(in: .whitespaces)))
                } header: {
                    Text("Enter IP address")
                } footer: {
                    Text("Tip: reserve the Hub's address in your router so it never changes.")
                }
            }
            .navigationTitle("Harmony Hub")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await scan() }
        }
    }

    private func scan() async {
        scanning = true
        found = await HubScanner.scan()
        scanning = false
        scannedOnce = true
        // First run with exactly one Hub: pick it without asking.
        if client.host == nil, found.count == 1 { choose(found[0].host) }
    }

    private func choose(_ host: String) {
        guard HubScanner.isValidIPv4(host) else { return }
        client.setHub(host)
        dismiss()
    }
}
