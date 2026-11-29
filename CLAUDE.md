# HarmonyRemote: project context

Also read HANDOFF.md for decisions, unverified assumptions, the UI spec, and the full Hub command lists.

Goal: a tile-based SwiftUI iOS app that replaces the Harmony remote, talking directly to the existing Logitech Harmony Hub over its local WebSocket API. The Harmony app on the phone is still used to edit activities.

## Hub facts
- Hub name "Basement", firmware 4.15.600, local WebSocket protocol confirmed working with `aioharmony` on port 8088.
- Activities (ID): Watch TV 6626871, Watch a DVD Movie 6626911, Watch Netflix 6627068, Play PS4 44913440, PowerOff -1.
- Devices (ID): Yamaha AV Receiver 15651624, Panasonic TV 15651644, Arris DVR (Bell Fibe) 59478934.
- Receiver and TV have discrete power and input commands. The DVR has `PowerToggle` only, so never send it from app logic.
- The PS4 cannot be controlled by the Hub (ignore for now). "Watch a DVD Movie" uses the PS4 as the player.
- The Yamaha DVD-S550 is now a CD player, is not in the Hub, and has no activity yet. Plan: add it in the Harmony phone app and create a "Listen to CDs" activity (receiver `InputCd`). The app builds tiles from the Hub's activity list, so it appears automatically.
- Ignore Sonos entries in the Hub config.

## Protocol (mirrors the aioharmony library)
0. The Hub's IP is not in the code: `HubScanner` probes port 8088 across the phone's Wi-Fi /24 on first launch (or the user enters it), and `HarmonyClient` saves it in UserDefaults (`hubHost`). Never commit a real IP; for local tools, use the router's DHCP reservation or `aioharmony --harmony_ip <ip>`.
1. `POST http://<hub>:8088/` body `{"id ": 1, "cmd": "setup.account?getProvisionInfo", "params": {}}` (the key is "id " with a trailing space) and header `Origin: http://sl.dhg.myharmony.com`. Response `data.activeRemoteId` is the hub ID and `data.discoveryServer` gives the domain.
2. WebSocket `ws://<hub>:8088/?domain=<domain>&hubId=<hubId>`.
3. Envelope: `{"hubId", "timeout": 5, "hbus": {"cmd", "id", "params"}}`.
4. Commands:
   - Config: `vnd.logitech.harmony/vnd.logitech.harmony.engine?config`, params `{"verb":"get","format":"json"}`.
   - Current activity: `...engine?getCurrentActivity`, same params.
   - Start activity: `harmony.activityengine?runactivity`, params `{"async":"true","timestamp":0,"activityId":"<id>"}`. Use "-1" to power off.
   - Button: `...engine?holdAction`, params `{"status":"press"|"release","timestamp":"0","verb":"render","action":"{\"command\":: \"VolumeUp\",\"type\":: \"IRCommand\",\"deviceId\":: \"15651624\"}"}`. The doubled colons are intentional.
   - Notifications: `type: connect.stateDigest?notify` (`data.activityStatus` 0 off, 1/2 starting, `data.activityId`), and `type: harmony.engine?startActivityFinished`.
- The local API is undocumented. Do not let the Hub firmware update if everything works.

## Status
- Xcode project created 2026-11-29 (`HarmonyRemote.xcodeproj`, sources in `HarmonyRemote/`). Builds with no errors or warnings (Xcode 26.6, iOS 16 target). Verified in the simulator: it connects to the Hub and loads the activity list. Not yet run on the iPhone; starting activities, button presses and state notifications are untested.
- Hub discovery (subnet scan + manual entry, Settings sheet from the gear icon) verified end to end in the simulator on 2026-11-29: fresh install → scan finds the Hub → connects → shows the running activity. If the Hub stops answering WebSocket requests while HTTP still works, power-cycle it.
- Ideas for later: number pad, Siri Shortcuts / App Intents, widget, Panasonic IP control, PS4.
