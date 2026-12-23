<img src="docs/icon.png" width="128" alt="Chamonitor icon: a green chameleon tail curled in a spiral">

# Chamonitor

Your monitor changes like a chameleon.

One-click profiles for external monitors on Mac. Choose Coding, Movie or Night from the menu
bar to set brightness, warmth, contrast, volume and input together, or let the app in front,
the time or the sunset choose for you.

Chamonitor changes the monitor's own settings through DDC/CI. If the monitor doesn't respond,
often because of a USB-C hub, it darkens the picture instead (software dimming).

## Features

- Profiles for brightness, warmth, contrast, volume and input
- Profiles that follow the app in front
- A schedule by time, sunrise or sunset
- Software dimming when the monitor or hub blocks commands
- A pause button that shows true colors for design work
- Shortcuts that work in every app

## Requirements

- Apple silicon Mac with macOS 13 or later
- Xcode or Apple's Command Line Tools
- For full control, a monitor with DDC/CI turned on in its own menu
- [m1ddc](https://github.com/waydabber/m1ddc): `brew install m1ddc`

## Check your monitor first

Some HDMI adapters block monitor commands, and DisplayLink docks don't support them.

    ./scripts/check-monitor.sh

## Build and install

    git clone https://github.com/tahabarznji/Chamonitor.git
    cd Chamonitor
    ./scripts/install.sh

This puts Chamonitor in your Applications folder and opens it. To build without installing,
run `./scripts/build-app.sh`.

A curled tail appears in the menu bar.

## Shortcuts

| Keys | Action |
|---|---|
| ⌃⌥⌘1 to ⌃⌥⌘6 | Choose a profile |
| ⌃⌥⌘↑ / ⌃⌥⌘↓ | Brighter / darker |

## Good to know

- Software dimming changes brightness only, not contrast, volume or input. It can't go
  brighter than the monitor's own setting.
- Warmth works with every monitor. Warmth and software dimming end when you quit the app.
- Choosing a profile by hand lasts until the next scheduled time.
- Scheduled changes never switch the input.
- After a profile switches input, you may need the monitor's buttons to switch back.
- Profiles are saved in `~/Library/Application Support/Chamonitor/config.json`.

## Development

`Sources/MonitorCore` holds the logic and `Sources/Chamonitor` the interface.
Run the tests with `swift test`.

## Credits

Monitor commands are sent by m1ddc (MIT), which is installed separately.

## License

[MIT](LICENSE)
