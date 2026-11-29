# HarmonyRemote

A faster, tile-based iPhone app for controlling a **Logitech Harmony Hub you've already set up**. Think of it as a better Harmony app for day-to-day use: big tiles to start your activities, a clean remote screen, and one-tap fixes, talking straight to the Hub over your home Wi-Fi.

> [!IMPORTANT]
> **This app assumes a working, pre-existing Harmony Hub configuration.** It doesn't add devices or create or edit activities. Keep using the official Logitech Harmony app for setup: anything you change there syncs to the Hub, and this app picks it up the next time it connects.

Not affiliated with or endorsed by Logitech. "Harmony" is a Logitech trademark.

![Activities screen](docs/activities.png)

## What it does

- **Activities**: one tile per activity on your Hub, plus Power off. The running activity is highlighted; tapping a tile starts it.
- **Remote**: volume, D-pad, transport and menu keys for the running activity. Volume repeats while held. "Fix it" re-runs the activity to put every device back on the right power and input.
- **Quick Actions**: one-tap fixes such as turning the TV on or off and changing its input.
- **Finds your Hub automatically**: on first launch it scans your Wi-Fi network for the Hub. You can also enter its IP address by hand (gear icon).

## Requirements

- A Logitech Harmony Hub (Harmony Elite, Companion, Pro or Hub) already set up with the Harmony app, firmware with the local WebSocket API on port 8088.
- An iPhone on iOS 16 or later, on the same Wi-Fi network as the Hub.
- A Mac with Xcode 16 or later to build and install it (there's no App Store build).

## Install

1. Clone the repo and open `HarmonyRemote.xcodeproj`.
2. Select the **HarmonyRemote** target > **Signing & Capabilities**, choose your Apple ID as **Team**, and change the bundle ID (`com.lyverovski.HarmonyRemote`) to something of your own.
3. Plug in your iPhone, choose it as the run destination, and press **Run**.
4. On the phone, trust the developer profile (**Settings > General > VPN & Device Management**), then allow **Local Network** access when the app asks. The app needs it to find and talk to the Hub.

With a free Apple ID the install expires after 7 days; press Run again to refresh it.

## Current limitations

- **Device routing is still specific to the author's setup.** The device IDs in `HarmonyRemote/HarmonyConfig.swift` (`DeviceID`) and the per-activity key layout (`RemoteProfile`) match one particular receiver, TV and cable box. Activities and Power off work on any Hub, but the Remote tab and Quick Actions need those IDs changed to your own devices (you can see them with [`aioharmony`](https://pypi.org/project/aioharmony/): `aioharmony --harmony_ip <hub-ip> show_config`). Reading this from the Hub's own config is planned.
- The Hub's local API is undocumented. If everything works, consider not updating the Hub's firmware.

## Development

- Sources are in `HarmonyRemote/` and tests in `HarmonyRemoteTests/` (Swift Testing). Both are synchronized folders, so new files join their target automatically. Run tests with ⌘U.
- `NSLocalNetworkUsageDescription` is a build setting; `NSAppTransportSecurity > NSAllowsLocalNetworking` (for `http://` and `ws://` on the LAN) lives in `HarmonyRemote/Info.plist` and is merged into the generated plist.

### How it talks to the Hub

The protocol mirrors the open-source [aioharmony](https://pypi.org/project/aioharmony/) library.

1. **Find**: probe port 8088 on every address in the phone's Wi-Fi subnet (narrowed to a /24). Hubs don't advertise over Bonjour, and Logitech's UDP broadcast discovery needs an Apple multicast entitlement.
2. **Provision**: `POST http://<hub>:8088/` with `setup.account?getProvisionInfo` returns the hub ID and domain.
3. **Connect**: open `ws://<hub>:8088/?domain=<domain>&hubId=<id>`.
4. **Talk**: JSON envelope `{"hubId", "timeout", "hbus": {"cmd", "id", "params"}}`. Commands used: `...engine?config`, `...engine?getCurrentActivity`, `harmony.activityengine?runactivity`, `...engine?holdAction` (press and release).
