# NTE Instrument Player

NTE Instrument Player turns MIDI files into live keyboard input for the piano and **Akane Rin’s Guitar** in Neverness to Everness (NTE). Version 2.0 is the revamped and rebranded release of NTE Piano MIDI Player. It runs on **macOS 14 Sonoma or later** on Apple silicon and Intel Macs.

[Download NTE Instrument Player v2.0](https://github.com/Kusanalee/NTE-Instrument-Player/releases/tag/v2.0.0)

## 30-second guitar demo

[![Watch Akane Rin’s Guitar play a MIDI arrangement in NTE](docs/assets/demo-akane-guitar.jpg)](https://github.com/Kusanalee/NTE-Instrument-Player/releases/download/v2.0.0/akane-rin-guitar-demo.mp4)

[Watch or download the 30-second MP4](https://github.com/Kusanalee/NTE-Instrument-Player/releases/download/v2.0.0/akane-rin-guitar-demo.mp4). Earlier piano demos are available for [21-key natural mode](https://github.com/user-attachments/assets/6fa1433e-bdae-4f38-a48a-de1f5a2a7db3) and [36-key chromatic mode](https://github.com/user-attachments/assets/2521ef8e-53aa-4931-8e45-697657d7a3ea).

## Install

1. Download **NTE-Instrument-Player-macOS.zip** from [Releases](https://github.com/Kusanalee/NTE-Instrument-Player/releases/latest).
2. Unzip it, move **NTE Instrument Player.app** into **Applications**, and open that copy.
3. If macOS blocks the first launch, go to **System Settings → Privacy & Security** and choose **Open Anyway** for the app you just downloaded. The release is ad-hoc signed and unnotarized.
4. Select an instrument and follow **Help → Setup Assistant** for its live playback requirements.

Upgrading from **NTE Piano MIDI Player** imports your settings and recent files on first launch. Grant keyboard access to the new **NTE Instrument Player** entry for live guitar or 21-key piano. macOS may request access again when you replace an ad-hoc signed build.

## Play a MIDI file

1. Choose **Piano** or **Akane Rin’s Guitar**. On Piano, select **21-key natural** or **36-key chromatic**.
2. Open or drag in a `.mid` or `.midi` file. Use **Listen** to hear the original MIDI through your speakers, or **Preview** to run the app’s arrangement without sending keys.
3. Enable, mute, or solo tracks to shape the arrangement.
4. Select **Live**, press **Play**, and switch to the matching instrument screen in NTE before the countdown ends.

| Instrument | Notes | Live setup |
| --- | --- | --- |
| Piano · 21-key natural | Three rows of seven natural notes | macOS keyboard posting permission |
| Piano · 36-key chromatic | Naturals, sharps, and flats using Shift and Control layers | Karabiner VirtualHID driver and the app’s background bridge |
| Akane Rin’s Guitar | E3–D♯6 across three chromatic rows, with simultaneous chords | macOS keyboard posting permission |

For guitar, use NTE’s 36-key note grid and press **V** in NTE to switch tones. **Clean** and **Distorted** use the same key layout. The separate in-game **Guitar Mode** controls are outside the current playback support.

## Configure live playback

### Keyboard access for guitar and 21-key piano

In Setup Assistant, choose **Open Permission Settings**. In **Privacy & Security**, enable the exact app copy shown in the assistant. The pane is **System & App Protection Override** on macOS 27.3 and later, **Device Control and Data Access** on macOS 27.0–27.2, and **Accessibility** on earlier supported versions. Use **Request Keyboard Access** to ask macOS for permission from the running app. On macOS 27.3 and later, if macOS offers **Choose Apps**, select **NTE**.

If **Check Again** still reports unavailable, quit and reopen the same app, then verify that the grant applies to the path shown in Setup Assistant. **NTE Instrument Player (Debug)** has a different bundle ID from the installed release and needs its own grant.

Use **Copy Permission Report** on the setup screen or in **Settings → Diagnostics** to capture the app path, bundle ID, signature, active playback backend, and macOS posting result. Enable **Advanced Developer Settings** in General to show Diagnostics.

### VirtualHID for 36-key piano

Choose **Install Karabiner Driver…** in Setup Assistant. The app checks Karabiner’s latest official release, verifies the package and its compatibility, and asks for administrator approval to install it. Choose **View Official Release** to install manually. A compatible full [Karabiner-Elements](https://karabiner-elements.pqrs.org/) installation also works.

The bridge requires **driver 1.8.0 and client protocol 7**. If the latest driver is incompatible, the upstream [v8.2.0 package](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice/releases/tag/v8.2.0) matches the pinned build dependency. Finish the extension approval and background-services steps in Setup Assistant. Manage the app’s helper in **Settings → General → Setup**.

NTE’s chromatic piano needs hardware-style modifier reports. The bridge accepts an authenticated local connection, limits input to the piano’s keys and modifiers, and releases held keys when playback ends or the connection drops.

## How the arrangement works

**Automatic** fits notes to the selected instrument’s range, groups nearby onsets into chords, omits General MIDI percussion, and reduces dense passages to fit NTE’s input limits. **Original** keeps the selected MIDI tracks and bypasses most automatic fitting while still applying the instrument’s physical key limits.

Use Advanced Developer Settings to adjust transpose, timing, and manual key mapping. The app can also export piano sheets with note names, degrees, or key labels. Pitch bends, aftertouch, and MIDI expression such as velocity dynamics have limited or no representation in the game.

Live playback pauses or stops when the foreground app falls outside the configured NTE names. Use of input automation is at your own risk and may be subject to the game’s rules. See [NTE’s privacy policy](https://static.pwsdk.com/nte/privacy/privacy.html) for its description of monitoring for unauthorized software.

## Build from source

Use Xcode with the macOS 26 SDK or newer. The app’s deployment target is macOS 14.

```sh
git clone --recurse-submodules https://github.com/Kusanalee/NTE-Instrument-Player.git
cd NTE-Instrument-Player
```

Open `NTEInstrumentPlayer.xcodeproj` and select the **NTEInstrumentPlayer** scheme. For an existing clone, run `git submodule update --init --recursive` before building.

```sh
xcodebuild -project NTEInstrumentPlayer.xcodeproj \
  -scheme NTEInstrumentPlayer -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO test

scripts/build_app.sh
```

The packaging script writes the signed app and ZIP to `dist/`. When reporting a bug, include your macOS version, instrument layout, and a permission report or small redistributable MIDI example when relevant. [Open an issue](https://github.com/Kusanalee/NTE-Instrument-Player/issues).

## License

[GNU General Public License v3.0](LICENSE). This project is independent of Hotta Studio. Neverness to Everness and its game assets belong to their respective owners.
