# Handoff: HarmonyRemote

Read CLAUDE.md first (Hub facts and protocol). This file adds the reasoning, the open risks, and the design spec.

## User and working style
- Wants a more iOS-like replacement for the Harmony remote's menu-based app: big tile buttons, not menus.
- Prefers well-formatted markdown, technical detail, and visuals/diagrams where they help.
- The old Harmony remote still works. Activities are still edited in the Harmony phone app and sync to the Hub. The desktop software no longer works. Do not break this workflow: the app should only start activities and send keys, never edit config.

## Decisions and why
- Reuse the existing Hub as the IR/Bluetooth bridge. iPhones have no IR, the Hub already holds working codes and sequences, and a Broadlink/ESP32 could not do the Hub's Bluetooth.
- v1 starts the Hub's own activities by ID instead of reimplementing sequences and delays. The Hub also tracks device power/input state, which avoids toggle-drift problems (the Arris DVR only has `PowerToggle`).
- The app talks to the Hub directly over WebSocket (no Home Assistant or Pi in the middle). Revisit if Siri/automations from outside the app are wanted.
- The Remote tab is routed per activity (see `RemoteProfile` in HarmonyConfig.swift): volume always goes to the Yamaha receiver, nav/channel keys go to the DVR (Watch TV) or the Panasonic TV (Netflix).
- Out of scope for now: Sony PS4 (the Hub never controlled it), Sonos entries in the Hub config (user does not use them from Harmony).

## Status and unverified assumptions
- Code was written without a Swift compiler. Nothing has been built or run.
- The protocol was taken from reading the `aioharmony` Python library source (pip package), not from live testing of the Swift client. `aioharmony show_config` against the Hub did succeed for the user (firmware 4.15.600, WebSocket).
- Unverified guesses to check on first run:
  - `connect.stateDigest?notify` `activityStatus` values (assumed 0 = off, 1/2 = starting) and that `startActivityFinished` carries `data.activityId`.
  - That `data.result` of getCurrentActivity is the activity ID as a string/number.
  - That sending press then release 50 ms apart works for taps (aioharmony sends them back to back by default).
  - Whether the Hub keeps repeating IR while a key is held between press and release (used for volume).
  - ATS / local network settings (Info.plist keys in README.md) are enough for `http://` and `ws://` to a LAN IP.
- Known rough edges in the code: reconnect logic is simple (4 s retry), no unit tests, unused `HarmonyError` cases may warn, `onChange(of:)` uses the iOS 16 form (deprecated warning on iOS 17).

## UI spec (from the approved mockup)
- Tab bar: Activities, Remote.
- Activities: title "Basement", 3-column grid in two sections. "Activities": Hub activities in Hub order, a greyed "Listen to Music" placeholder (hidden once the Hub has a music/CD activity), then "Power off" (always last). "Quick Actions": Turn on TV / Turn off TV (discrete TV PowerOn/PowerOff) and Change TV Input (menu of TV Input* commands). Tile = SF Symbol icon top-left, name bottom-left, status line ("Running", "Starting…"). The running tile has an accent fill and a 2 pt accent border. Tap gives haptic feedback. Layout logic lives in `HomeLayout` / `QuickActions` (HarmonyConfig.swift) and is unit-tested in HarmonyRemoteTests.
- Remote: nav title is the running activity, toolbar "Fix it" re-sends the activity. Top area: volume column (+, mute, -) and, for Watch TV, a channel column (up, Guide, down). Below: D-pad with OK, a transport row (rewind, play, pause, fast forward), then a row of Menu/Info/Exit (DVR) or Return/Home/Menu (TV). Volume keys send press on touch-down and release on touch-up.
- Possible later addition: number pad.

## Hub command reference (from `aioharmony show_config`)
- Yamaha AV Receiver (15651624), all discrete: `PowerOn-Main`, `PowerOff-Main`, `PowerOn-Zone1`, `PowerOff-Zone1`, `VolumeUp`, `VolumeDown`, `Mute`, inputs `InputDvd`, `InputCbl/Sat`, `InputDtv`, `InputDvr/Vcr2`, `InputVcr1`, `InputV-Aux`, `InputCd`, `InputCdr`, `InputMd/Tape`, `InputTuner`, `InputAm`, `InputFm`, `InputPhono`, `InputMultiChIn`, sound modes `SF-Movie`, `SF-Music`, `SF-TvTheater`, `SF-Stereo`, `SF-THX`, etc., plus Zone 2 commands.
- Panasonic TV (15651644): `PowerOn`, `PowerOff`, `PowerToggle`, `InputHdmi1/2/3`, `InputComponent`, `InputVideo`, `InputAnt/CableIn`, `Netflix`, `Apps`, `Home`, `Return`, `Menu`, `Exit`, `Info`, D-pad (`DirectionUp/Down/Left/Right`, `OK`), transport, digits, `ChannelUp/Down`, volume, `Mute`.
- Arris DVR (59478934): `PowerToggle` only (avoid), digits, `ChannelUp/Down`, `Guide`, `Info`, `Menu`, `Exit`, `Select`, D-pad, transport (`Play`, `Pause`, `Rewind`, `FastForward`, `Record`, `Stop`), `OnDemand`, `Apps`, `PVR`.
- The Fibe box is a DVR that records, so leave it powered on.

## Suggested next steps
1. Create the Xcode project per README.md, build, fix compile errors.
2. Run on the user's iPhone (same Wi-Fi as the Hub), confirm connect, the activity list, and "Running" state.
3. Test start activity, power off, volume hold, D-pad, and "Fix it". Watch the Hub's responses and adjust the notification handling above if state gets out of sync.
4. Have the user add a "Listen to CDs" activity (and the Yamaha DVD-S550 as a Hub device) in the Harmony phone app; confirm the tile appears.
5. Then consider: number pad, Siri Shortcuts / App Intents, a widget, haptics/animation polish, Panasonic IP control, PS4.
