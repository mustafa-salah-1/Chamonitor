<p align="center"><img src="docs/icon.png" width="180" alt="Chamonitor app icon: a green chameleon tail curled in a spiral"></p>

# Chamonitor

Your monitor changes like a chameleon. Chamonitor is a small, free menu bar app that gives your external monitor one-click profiles.

Pick Coding, Movie or Night to set brightness, warmth, contrast, volume and input together. Or let it blend in by itself, with the app in front, the time of day, the sunset or your laptop's own screen.

<p align="center"><img src="docs/panel.png" width="560" alt="The Chamonitor panel with the Coding profile in use, and again with Night in use"></p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-000000?style=flat&logo=apple&logoColor=white" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon-only-29c75c?style=flat" alt="Apple silicon only">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-f05138?style=flat&logo=swift&logoColor=white" alt="Swift 5.9 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue?style=flat" alt="MIT license"></a>
</p>

<p align="center"><a href="#install"><b>Install Chamonitor</b></a></p>

## Features

- Set brightness, warmth, contrast, volume and input with one click
- Match the monitor's brightness to your laptop's screen
- Use a profile while a certain app is in front, then go back to your earlier settings
- Change profiles at set times, or at sunrise and sunset
- Darken the picture in software when the monitor or hub blocks commands
- Pause for 30 minutes to see true colors for design work
- Use keyboard shortcuts in every app
- Can start at login

## Install

You need an Apple silicon Mac with macOS 13 or later, and Xcode or Apple's Command Line Tools.

1. Install [m1ddc](https://github.com/waydabber/m1ddc), which sends the commands to your monitor:

   ```bash
   brew install m1ddc
   ```

2. Build Chamonitor and put it in Applications:

   ```bash
   git clone https://github.com/tahabarznji/Chamonitor.git
   cd Chamonitor
   ./scripts/install.sh
   ```

3. Look for the curled tail in the menu bar. Chamonitor has no Dock icon.

## Will it work with my monitor?

Chamonitor changes the monitor's own settings through DDC/CI, which must be turned on in the monitor's menu. Some hubs and HDMI adapters block these commands, and DisplayLink docks don't support them. To check yours, run this. It changes the brightness for two seconds, then restores it:

```bash
./scripts/check-monitor.sh
```

If the commands don't get through, Chamonitor darkens the picture instead:

| | Monitor accepts commands | Software dimming |
|---|---|---|
| Brightness | Yes | Yes, but no brighter than the monitor's own setting |
| Warmth | Yes | Yes |
| Contrast, volume, input | Yes, if the monitor supports them | No |

## Shortcuts

| Keys | Action |
|---|---|
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>1</kbd> to <kbd>6</kbd> | Choose a profile |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>↑</kbd> | Brighter |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>↓</kbd> | Darker |

## Good to know

- **Match laptop brightness** copies the laptop's level, including automatic changes. Profiles then change everything except brightness. Changing the monitor's brightness by hand turns it off. It needs the laptop's lid open.
- **The same level can look different** on two screens, because one may be brighter than the other.
- **Warmth and software dimming end** when you quit the app.
- **A profile chosen by hand** lasts until the next scheduled time.
- **Scheduled changes never switch the input.** After a profile switches it, you may need the monitor's buttons to switch back.
- **Your profiles** are saved in `~/Library/Application Support/Chamonitor/config.json`.

## Build from source

```bash
./scripts/build-app.sh       # build dist/Chamonitor.app
./scripts/install.sh         # build, copy to Applications and open
swift test                   # run the tests
```

Chamonitor is written in Swift and SwiftUI. `Sources/MonitorCore` holds the logic and `Sources/Chamonitor` the interface. Monitor commands are sent by [m1ddc](https://github.com/waydabber/m1ddc) (MIT), which is installed separately.

## License

[MIT](LICENSE)
